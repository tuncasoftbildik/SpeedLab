import Foundation

/// Ölçüm sırasında canlı bildirim: faz ilerlemesi, ham anlık hız ve yumuşatıcının ihtiyaç duyduğu zamanlar.
struct TransferProgress {
    /// Fazın ilerlemesi (0-1).
    let progress: Double
    /// Ham anlık hız (Mbps).
    let mbps: Double
    /// Örneğin alındığı an (CFAbsoluteTime, sn).
    let timestamp: TimeInterval
    /// Geçerli aktarımın (fazın) başından beri geçen süre (sn).
    let transferElapsed: TimeInterval
}

/// Ölçüm sunucusu uçları. Önce SpeedLab İstanbul sunucusu (yalnız IPv4, Speedtest.net gibi yakın
/// sunucu), ulaşılamazsa Cloudflare. Cloudflare'in IPv6 yolu bazı operatörlerde çok yavaş olduğu için
/// birincil sunucu bizim.
struct ServerEndpoints: Equatable {
    let name: String
    let pingURL: URL
    let uploadURL: URL
    /// Tek indirme isteğinin boyutu; akış bitince aynı boyutta yenisi açılır.
    let downloadChunk: Int
    private let downloadBase: String
    private let downloadParam: String

    func downloadURL(bytes: Int) -> URL {
        URL(string: "\(downloadBase)?\(downloadParam)=\(bytes)&r=\(UInt32.random(in: 0...UInt32.max))")!
    }

    static let istanbul = ServerEndpoints(
        name: "SpeedLab İstanbul",
        pingURL: URL(string: "https://olcum.speedlabtest.com/ping")!,
        uploadURL: URL(string: "https://olcum.speedlabtest.com/yukle")!,
        downloadChunk: 25_000_000,
        downloadBase: "https://olcum.speedlabtest.com/indir",
        downloadParam: "boyut"
    )

    static let cloudflare = ServerEndpoints(
        name: "Cloudflare",
        pingURL: URL(string: "https://speed.cloudflare.com/__down?bytes=0")!,
        uploadURL: URL(string: "https://speed.cloudflare.com/__up")!,
        downloadChunk: 10_000_000,
        downloadBase: "https://speed.cloudflare.com/__down",
        downloadParam: "bytes"
    )

    /// Deneme sırası.
    static let candidates: [ServerEndpoints] = [.istanbul, .cloudflare]
}

/// Toplam baytı sayar; anlık hız (son pencere) ve ısınma sonrası nihai hızı verir.
/// Saat dışarıdan verilir; test edilebilir.
final class ByteMeter {
    private let lock = NSLock()
    private var total: Int64 = 0
    private var history: [(t: TimeInterval, bytes: Int64)] = []
    private var warmupMark: (t: TimeInterval, bytes: Int64)?

    func add(_ n: Int64) {
        lock.lock(); total += n; lock.unlock()
    }

    var totalBytes: Int64 {
        lock.lock(); defer { lock.unlock() }
        return total
    }

    /// Bir örnek kaydeder ve son `window` saniyedeki hızı (Mbps) döndürür.
    func sample(at t: TimeInterval, window: TimeInterval = 1.0) -> Double {
        let now = totalBytes
        history.append((t, now))
        // Taban: pencere başından önceki en yeni örnek.
        while history.count > 1, history[1].t <= t - window {
            history.removeFirst()
        }
        guard let first = history.first, t > first.t else { return 0 }
        return Double(now - first.bytes) * 8.0 / 1_000_000.0 / (t - first.t)
    }

    /// Isınma bitişini işaretler (TCP yavaş başlangıcı nihai sonuca katılmaz).
    func markWarmup(at t: TimeInterval) {
        warmupMark = (t, totalBytes)
    }

    /// Isınma işaretinden `t` anına dek ortalama hız (Mbps). İşaret yoksa `start`tan itibaren.
    func finalMbps(at t: TimeInterval, start: TimeInterval) -> Double {
        let mark = warmupMark ?? (start, 0)
        let dt = t - mark.t
        guard dt > 0 else { return 0 }
        return Double(totalBytes - mark.bytes) * 8.0 / 1_000_000.0 / dt
    }
}

class SpeedTestService {
    /// Paralel akış sayıları ve faz süresi (Speedtest.net benzeri çoklu bağlantı, sabit süre).
    var downloadStreams = 6
    var uploadStreams = 4
    var phaseDuration: TimeInterval = 10
    static let warmupRatio = 0.25
    static let sampleInterval: TimeInterval = 0.25
    static let uploadChunk = 4_000_000

    private let candidates: [ServerEndpoints]
    private(set) var endpoints: ServerEndpoints?

    init(candidates: [ServerEndpoints] = ServerEndpoints.candidates) {
        self.candidates = candidates
    }

    // MARK: - Sunucu seçimi
    /// Sırayla adayları yoklar; 3 sn içinde yanıt veren ilk sunucu seçilir.
    func resolveServer() async -> ServerEndpoints {
        for candidate in candidates.dropLast() {
            if await Self.reachable(candidate.pingURL) {
                endpoints = candidate
                return candidate
            }
        }
        let last = candidates.last ?? .cloudflare
        endpoints = last
        return last
    }

    private static func reachable(_ url: URL) async -> Bool {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.timeoutInterval = 3
        for _ in 0..<2 {
            if let (_, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) {
                return true
            }
        }
        return false
    }

    private func currentEndpoints() async -> ServerEndpoints {
        if let endpoints { return endpoints }
        return await resolveServer()
    }

    // MARK: - Ping Test
    /// Her ölçümün başı: sunucu yeniden seçilir. 10 istek; kırpılmış ortalama, jitter ardışık farkların ortalaması.
    func measurePing(count: Int = 10) async -> (ping: Double, jitter: Double, loss: Double) {
        let server = await resolveServer()
        var pings: [Double] = []

        for _ in 0..<count {
            let start = CFAbsoluteTimeGetCurrent()
            do {
                var request = URLRequest(url: server.pingURL)
                request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
                request.timeoutInterval = 10
                let (_, response) = try await URLSession.shared.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { continue }
                pings.append((CFAbsoluteTimeGetCurrent() - start) * 1000)
            } catch {
                continue
            }
        }

        return Self.pingStats(pings, count: count)
    }

    static func pingStats(_ pings: [Double], count: Int) -> (ping: Double, jitter: Double, loss: Double) {
        let loss = count > 0 ? Double(count - pings.count) / Double(count) : 0
        guard pings.count >= 2 else { return (0, 0, loss) }

        let sorted = pings.sorted()
        let trimmed = Array(sorted.dropFirst().dropLast())
        let avgPing = trimmed.isEmpty ? sorted.reduce(0, +) / Double(sorted.count) : trimmed.reduce(0, +) / Double(trimmed.count)

        var jitterSum = 0.0
        for i in 1..<pings.count {
            jitterSum += abs(pings[i] - pings[i - 1])
        }
        return (avgPing, jitterSum / Double(pings.count - 1), loss)
    }

    // MARK: - Download Test
    /// Çoklu paralel akış, sabit süre. progressHandler ~0,25 sn'de bir son 1 sn'nin hızını alır.
    /// Sonuç = ısınma (ilk %25) sonrası toplam bayt / süre. İstanbul sunucusu hiç veri vermezse Cloudflare denenir.
    func measureDownload(progressHandler: @escaping (TransferProgress) -> Void) async -> Double {
        let server = await currentEndpoints()
        let result = await runPhase(server: server, upload: false, progressHandler: progressHandler)
        if result == 0, server != .cloudflare, candidates.contains(.cloudflare) {
            endpoints = .cloudflare
            return await runPhase(server: .cloudflare, upload: false, progressHandler: progressHandler)
        }
        return result
    }

    // MARK: - Upload Test
    func measureUpload(progressHandler: @escaping (TransferProgress) -> Void) async -> Double {
        let server = await currentEndpoints()
        let result = await runPhase(server: server, upload: true, progressHandler: progressHandler)
        if result == 0, server != .cloudflare, candidates.contains(.cloudflare) {
            endpoints = .cloudflare
            return await runPhase(server: .cloudflare, upload: true, progressHandler: progressHandler)
        }
        return result
    }

    private func runPhase(server: ServerEndpoints, upload: Bool,
                          progressHandler: @escaping (TransferProgress) -> Void) async -> Double {
        let meter = ByteMeter()
        let streams = upload ? uploadStreams : downloadStreams
        let transfer = MultiStreamTransfer(server: server, upload: upload, streams: streams,
                                           uploadChunk: Self.uploadChunk, meter: meter)
        let duration = phaseDuration
        let start = CFAbsoluteTimeGetCurrent()
        transfer.start()
        defer { transfer.stop() }

        var warmed = false
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: UInt64(Self.sampleInterval * 1_000_000_000))
            let now = CFAbsoluteTimeGetCurrent()
            let elapsed = now - start
            if !warmed && elapsed >= duration * Self.warmupRatio {
                meter.markWarmup(at: now)
                warmed = true
            }
            let mbps = meter.sample(at: now)
            progressHandler(TransferProgress(progress: min(elapsed / duration, 1.0), mbps: mbps,
                                             timestamp: now, transferElapsed: elapsed))
            if elapsed >= duration { break }
            // Hiçbir akış veri taşıyamıyorsa (sunucu düştü) boşuna 10 sn bekleme.
            if elapsed >= 4, meter.totalBytes == 0 { break }
        }
        let end = CFAbsoluteTimeGetCurrent()
        return meter.totalBytes == 0 ? 0 : meter.finalMbps(at: end, start: start)
    }
}

/// N paralel akış: her akış biten isteğin yerine yenisini açar; baytlar `ByteMeter`a parça parça
/// (temsilci geri çağrılarıyla) yazılır. Bayt bayt döngü yok, yüksek hızda işlemciyi tıkamaz.
private final class MultiStreamTransfer: NSObject, URLSessionDataDelegate {
    private let server: ServerEndpoints
    private let upload: Bool
    private let streams: Int
    private let meter: ByteMeter
    private let payload: Data
    private var session: URLSession!
    private let lock = NSLock()
    private var stopped = false
    private var failures = 0

    init(server: ServerEndpoints, upload: Bool, streams: Int, uploadChunk: Int, meter: ByteMeter) {
        self.server = server
        self.upload = upload
        self.streams = streams
        self.meter = meter
        self.payload = upload ? Data(count: uploadChunk) : Data()
        super.init()
        let config = URLSessionConfiguration.ephemeral
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpMaximumConnectionsPerHost = streams
        config.timeoutIntervalForRequest = 15
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        session = URLSession(configuration: config, delegate: self, delegateQueue: queue)
    }

    func start() {
        for _ in 0..<streams { launch() }
    }

    func stop() {
        lock.lock(); stopped = true; lock.unlock()
        session.invalidateAndCancel()
    }

    private var isStopped: Bool {
        lock.lock(); defer { lock.unlock() }
        return stopped
    }

    private func launch() {
        guard !isStopped else { return }
        if upload {
            var request = URLRequest(url: server.uploadURL)
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            session.uploadTask(with: request, from: payload).resume()
        } else {
            session.dataTask(with: URLRequest(url: server.downloadURL(bytes: server.downloadChunk))).resume()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if !upload { meter.add(Int64(data.count)) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64,
                    totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        if upload { meter.add(bytesSent) }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        let ok = (response as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? false
        completionHandler(ok ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard !isStopped else { return }
        if error != nil {
            failures += 1
            // Sürekli hata veren sunucuyu döngüyle dövme; akış başına 3 hata hakkı.
            guard failures <= streams * 3 else { return }
        }
        launch()
    }
}

import Foundation

/// Uzaktan reklam ayarı (GitHub Pages: docs/reklam.json).
/// Ayrıştırma saf ve yan etkisiz; geçersiz ya da eksik alan o alanın varsayılanına düşer,
/// sayısal değerler makul aralığa sıkıştırılır. Varsayılanlar 1.3.2 davranışıyla birebir aynıdır.
struct RemoteAdConfig: Equatable {
    var appOpenEnabled: Bool
    var interstitialEveryNTests: Int
    var interstitialMinSeconds: Int
    var bannerEnabled: Bool

    /// Kodda gömülü varsayılanlar (ağ da önbellek de yoksa).
    static let defaults = RemoteAdConfig(
        appOpenEnabled: false,
        interstitialEveryNTests: 3,
        interstitialMinSeconds: 90,
        bannerEnabled: true
    )

    static let everyNTestsRange = 1...10
    static let minSecondsRange = 30...600

    var interstitialMinInterval: TimeInterval { TimeInterval(interstitialMinSeconds) }

    /// JSON nesnesi değilse nil (ağ hatası gibi sayılır, önbelleğe düşülür).
    /// Nesneyse her alan ayrı ayrı doğrulanır.
    static func parse(_ data: Data) -> RemoteAdConfig? {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else { return nil }
        let d = defaults
        return RemoteAdConfig(
            appOpenEnabled: bool(dict["appOpenEnabled"]) ?? d.appOpenEnabled,
            interstitialEveryNTests: int(dict["interstitialEveryNTests"])
                .map { clamp($0, everyNTestsRange) } ?? d.interstitialEveryNTests,
            interstitialMinSeconds: int(dict["interstitialMinSeconds"])
                .map { clamp($0, minSecondsRange) } ?? d.interstitialMinSeconds,
            bannerEnabled: bool(dict["bannerEnabled"]) ?? d.bannerEnabled
        )
    }

    /// Öncelik: taze indirilen → önbellek → gömülü varsayılan.
    static func resolve(fetched: Data?, cached: Data?) -> RemoteAdConfig {
        if let fetched, let config = parse(fetched) { return config }
        if let cached, let config = parse(cached) { return config }
        return defaults
    }

    // MARK: - Alan doğrulama

    /// Yalnız JSON true/false kabul edilir (1/0 ya da "true" değil).
    private static func bool(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    /// Yalnız sonlu sayı kabul edilir; ondalık aşağı yuvarlanır. Bool ve dizge geçersiz.
    private static func int(_ value: Any?) -> Int? {
        guard let number = value as? NSNumber,
              CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        let double = number.doubleValue
        guard double.isFinite else { return nil }
        // Int taşmasını önlemek için önce makul bir aralığa çek.
        return Int(min(max(double.rounded(.down), -1_000_000), 1_000_000))
    }

    private static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(max(value, range.lowerBound), range.upperBound)
    }
}

/// Son başarılı ayar dosyasının ham hâli (UserDefaults). Testlerde ayrı suite verilir.
final class RemoteAdConfigStore {
    private let defaults: UserDefaults
    static let key = "ads.remoteConfig.lastGood"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var cachedData: Data? { defaults.data(forKey: Self.key) }

    /// Yalnız ayrıştırılabilen veri saklanır; bozuk yanıt önbelleği ezmez.
    @discardableResult
    func storeIfValid(_ data: Data) -> Bool {
        guard RemoteAdConfig.parse(data) != nil else { return false }
        defaults.set(data, forKey: Self.key)
        return true
    }

    var current: RemoteAdConfig { RemoteAdConfig.resolve(fetched: nil, cached: cachedData) }
}

/// Ayar dosyasını kısa zaman aşımıyla indirir. Hiçbir kişisel veri gönderilmez (düz GET).
enum RemoteAdConfigLoader {
    static let url = URL(string: "https://tuncasoftbildik.github.io/SpeedLab/reklam.json")!
    static let timeout: TimeInterval = 3

    /// Başarılıysa (HTTP 200 + geçerli JSON nesnesi) ham veriyi döner, değilse nil.
    static func fetch(session: URLSession = makeSession()) async -> Data? {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              RemoteAdConfig.parse(data) != nil else { return nil }
        return data
    }

    static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.timeoutIntervalForResource = timeout
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        return URLSession(configuration: config)
    }
}

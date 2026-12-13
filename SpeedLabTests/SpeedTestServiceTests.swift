import XCTest
@testable import SpeedLab

final class SpeedTestServiceTests: XCTestCase {
    /// Birincil sunucu İstanbul, yedek Cloudflare.
    func test_candidateOrder_istanbulFirst() {
        XCTAssertEqual(ServerEndpoints.candidates.map(\.name), ["SpeedLab İstanbul", "Cloudflare"])
        XCTAssertEqual(ServerEndpoints.istanbul.pingURL.absoluteString, "https://olcum.speedlabtest.com/ping")
        XCTAssertEqual(ServerEndpoints.istanbul.uploadURL.absoluteString, "https://olcum.speedlabtest.com/yukle")
    }

    /// İndirme adresi sunucunun parametresini kullanır ve önbelleği kırmak için her seferinde farklıdır.
    func test_downloadURL_usesServerParamAndIsUnique() {
        let a = ServerEndpoints.istanbul.downloadURL(bytes: 25_000_000).absoluteString
        let b = ServerEndpoints.istanbul.downloadURL(bytes: 25_000_000).absoluteString
        XCTAssertTrue(a.hasPrefix("https://olcum.speedlabtest.com/indir?boyut=25000000&r="))
        XCTAssertNotEqual(a, b)
        let cf = ServerEndpoints.cloudflare.downloadURL(bytes: 10_000_000).absoluteString
        XCTAssertTrue(cf.hasPrefix("https://speed.cloudflare.com/__down?bytes=10000000&r="))
    }

    /// İstanbul sunucusu canlıdakiyle aynı 100 MB sınırının altında kalmalı.
    func test_downloadChunk_withinServerLimit() {
        XCTAssertLessThanOrEqual(ServerEndpoints.istanbul.downloadChunk, 100_000_000)
    }

    /// Anlık hız: son 1 sn'deki bayt / süre.
    func test_byteMeter_windowRate() {
        let m = ByteMeter()
        _ = m.sample(at: 0)
        // Saniyede 12,5 MB = 100 Mbps, 0,25 sn adımlarla 3 sn.
        var last = 0.0
        for i in 1...12 {
            m.add(3_125_000)
            last = m.sample(at: Double(i) * 0.25)
        }
        XCTAssertEqual(last, 100, accuracy: 0.01)
    }

    /// Hız değişince anlık değer eski veriyle sulanmaz: 1 sn sonra yeni hıza oturur.
    func test_byteMeter_windowFollowsChange() {
        let m = ByteMeter()
        _ = m.sample(at: 0)
        for i in 1...8 { m.add(3_125_000); _ = m.sample(at: Double(i) * 0.25) }      // 100 Mbps, 2 sn
        var last = 0.0
        for i in 9...16 { m.add(6_250_000); last = m.sample(at: Double(i) * 0.25) }  // 200 Mbps, 2 sn
        XCTAssertEqual(last, 200, accuracy: 0.01)
    }

    /// Nihai sonuç ısınma (yavaş başlangıç) dilimini dışarıda bırakır.
    func test_byteMeter_finalExcludesWarmup() {
        let m = ByteMeter()
        m.add(1_250_000)                 // ilk 2,5 sn: yavaş başlangıç (4 Mbps)
        m.markWarmup(at: 2.5)
        m.add(93_750_000)                // sonraki 7,5 sn: 100 Mbps
        XCTAssertEqual(m.finalMbps(at: 10, start: 0), 100, accuracy: 0.01)
    }

    func test_byteMeter_finalWithoutWarmupUsesStart() {
        let m = ByteMeter()
        m.add(12_500_000)
        XCTAssertEqual(m.finalMbps(at: 2, start: 1), 100, accuracy: 0.01)
        XCTAssertEqual(m.finalMbps(at: 1, start: 1), 0)
    }

    /// Kırpılmış ortalama (en küçük ve en büyük atılır), jitter ve kayıp.
    func test_pingStats() {
        let r = SpeedTestService.pingStats([10, 12, 50, 11, 9], count: 10)
        XCTAssertEqual(r.ping, 11, accuracy: 0.001)       // 10, 12, 11
        XCTAssertEqual(r.loss, 0.5, accuracy: 0.001)
        XCTAssertEqual(r.jitter, (2 + 38 + 39 + 2) / 4.0, accuracy: 0.001)
        XCTAssertEqual(SpeedTestService.pingStats([5], count: 3).ping, 0)
    }
}

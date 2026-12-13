import XCTest
@testable import SpeedLab

final class RemoteAdConfigTests: XCTestCase {
    private func data(_ json: String) -> Data { Data(json.utf8) }

    /// Gömülü varsayılanlar 1.3.2 davranışıyla aynı olmalı.
    func test_defaultsMatchPreviousBehaviour() {
        let d = RemoteAdConfig.defaults
        XCTAssertFalse(d.appOpenEnabled)
        XCTAssertEqual(d.interstitialEveryNTests, 3)
        XCTAssertEqual(d.interstitialMinSeconds, 90)
        XCTAssertEqual(d.interstitialMinInterval, 90)
        XCTAssertTrue(d.bannerEnabled)
    }

    func test_parsesValidConfig() {
        let c = RemoteAdConfig.parse(data("""
        {"appOpenEnabled": true, "interstitialEveryNTests": 5, "interstitialMinSeconds": 120, "bannerEnabled": false}
        """))
        XCTAssertEqual(c, RemoteAdConfig(appOpenEnabled: true, interstitialEveryNTests: 5,
                                         interstitialMinSeconds: 120, bannerEnabled: false))
    }

    func test_emptyObjectFallsBackToDefaults() {
        XCTAssertEqual(RemoteAdConfig.parse(data("{}")), .defaults)
    }

    func test_missingFieldsFallBackIndividually() {
        let c = RemoteAdConfig.parse(data(#"{"interstitialEveryNTests": 4}"#))
        XCTAssertEqual(c?.interstitialEveryNTests, 4)
        XCTAssertEqual(c?.interstitialMinSeconds, 90)
        XCTAssertEqual(c?.appOpenEnabled, false)
        XCTAssertEqual(c?.bannerEnabled, true)
    }

    func test_wrongTypesFallBackToDefaults() {
        let c = RemoteAdConfig.parse(data("""
        {"appOpenEnabled": "true", "interstitialEveryNTests": "5", "interstitialMinSeconds": true, "bannerEnabled": 0}
        """))
        XCTAssertEqual(c, .defaults)
    }

    func test_nullFieldsFallBackToDefaults() {
        let c = RemoteAdConfig.parse(data("""
        {"appOpenEnabled": null, "interstitialEveryNTests": null, "interstitialMinSeconds": null, "bannerEnabled": null}
        """))
        XCTAssertEqual(c, .defaults)
    }

    func test_numbersClampedToRange() {
        let low = RemoteAdConfig.parse(data(#"{"interstitialEveryNTests": 0, "interstitialMinSeconds": 5}"#))
        XCTAssertEqual(low?.interstitialEveryNTests, 1)
        XCTAssertEqual(low?.interstitialMinSeconds, 30)

        let high = RemoteAdConfig.parse(data(#"{"interstitialEveryNTests": 99, "interstitialMinSeconds": 100000}"#))
        XCTAssertEqual(high?.interstitialEveryNTests, 10)
        XCTAssertEqual(high?.interstitialMinSeconds, 600)

        let negative = RemoteAdConfig.parse(data(#"{"interstitialEveryNTests": -3, "interstitialMinSeconds": -1}"#))
        XCTAssertEqual(negative?.interstitialEveryNTests, 1)
        XCTAssertEqual(negative?.interstitialMinSeconds, 30)

        let huge = RemoteAdConfig.parse(data(#"{"interstitialEveryNTests": 1e300}"#))
        XCTAssertEqual(huge?.interstitialEveryNTests, 10)
    }

    func test_fractionalNumbersRoundedDown() {
        let c = RemoteAdConfig.parse(data(#"{"interstitialEveryNTests": 4.9, "interstitialMinSeconds": 120.7}"#))
        XCTAssertEqual(c?.interstitialEveryNTests, 4)
        XCTAssertEqual(c?.interstitialMinSeconds, 120)
    }

    func test_nonObjectIsRejected() {
        XCTAssertNil(RemoteAdConfig.parse(data("not json")))
        XCTAssertNil(RemoteAdConfig.parse(data("[1,2,3]")))
        XCTAssertNil(RemoteAdConfig.parse(data("true")))
        XCTAssertNil(RemoteAdConfig.parse(Data()))
        XCTAssertNil(RemoteAdConfig.parse(data("<html>404</html>")))
    }

    func test_resolvePrefersFetchedThenCachedThenDefaults() {
        let fetched = data(#"{"interstitialEveryNTests": 7}"#)
        let cached = data(#"{"interstitialEveryNTests": 2}"#)
        XCTAssertEqual(RemoteAdConfig.resolve(fetched: fetched, cached: cached).interstitialEveryNTests, 7)
        XCTAssertEqual(RemoteAdConfig.resolve(fetched: nil, cached: cached).interstitialEveryNTests, 2)
        XCTAssertEqual(RemoteAdConfig.resolve(fetched: data("garbage"), cached: cached).interstitialEveryNTests, 2)
        XCTAssertEqual(RemoteAdConfig.resolve(fetched: nil, cached: nil), .defaults)
        XCTAssertEqual(RemoteAdConfig.resolve(fetched: nil, cached: data("garbage")), .defaults)
    }

    func test_storeKeepsLastGoodAndIgnoresGarbage() {
        let suite = "RemoteAdConfigTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = RemoteAdConfigStore(defaults: defaults)

        XCTAssertEqual(store.current, .defaults)
        XCTAssertTrue(store.storeIfValid(data(#"{"appOpenEnabled": true, "interstitialMinSeconds": 200}"#)))
        XCTAssertEqual(store.current.appOpenEnabled, true)
        XCTAssertEqual(store.current.interstitialMinSeconds, 200)

        XCTAssertFalse(store.storeIfValid(data("<html>oops</html>")))
        XCTAssertEqual(store.current.interstitialMinSeconds, 200, "bozuk yanıt önbelleği ezmemeli")
    }

    /// Repodaki docs/reklam.json gömülü varsayılanlarla aynı olmalı (yayındaki dosya davranışı değiştirmesin).
    func test_publishedFileMatchesDefaults() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("docs/reklam.json")
        let fileData = try Data(contentsOf: url)
        XCTAssertEqual(RemoteAdConfig.parse(fileData), .defaults)
    }
}

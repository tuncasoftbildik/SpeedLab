import XCTest
@testable import SpeedLab

final class ReviewPromptPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 24 * 60 * 60

    private func ask(
        _ state: ReviewPromptPolicy.State,
        succeeded: Bool = true,
        download: Double = 50,
        adShown: Bool = false,
        version: String = "1.3.1",
        at: Date? = nil
    ) -> Bool {
        ReviewPromptPolicy.shouldPrompt(
            state: state, testSucceeded: succeeded, downloadMbps: download,
            interstitialShown: adShown, appVersion: version, now: at ?? now)
    }

    func test_threshold_needsThreeSuccessfulTests() {
        XCTAssertFalse(ask(.init(successfulTests: 2)))
        XCTAssertTrue(ask(.init(successfulTests: 3)))
        XCTAssertTrue(ask(.init(successfulTests: 10)))
    }

    func test_onlyGoodResults() {
        XCTAssertFalse(ask(.init(successfulTests: 5), download: 9.9))
        XCTAssertTrue(ask(.init(successfulTests: 5), download: 10))
        XCTAssertFalse(ask(.init(successfulTests: 5), download: .nan))
    }

    func test_failedTestNeverPrompts() {
        XCTAssertFalse(ask(.init(successfulTests: 5), succeeded: false))
        XCTAssertFalse(ReviewPromptPolicy.isSuccessful(downloadMbps: 0, uploadMbps: 20))
        XCTAssertFalse(ReviewPromptPolicy.isSuccessful(downloadMbps: 50, uploadMbps: 0))
        XCTAssertFalse(ReviewPromptPolicy.isSuccessful(downloadMbps: .infinity, uploadMbps: 5))
        XCTAssertTrue(ReviewPromptPolicy.isSuccessful(downloadMbps: 50, uploadMbps: 5))
    }

    func test_interstitialShownSkips() {
        XCTAssertFalse(ask(.init(successfulTests: 5), adShown: true))
    }

    func test_oncePerVersion() {
        let asked = ReviewPromptPolicy.State(successfulTests: 9, lastPromptVersion: "1.3.1",
                                             lastPromptAt: now.addingTimeInterval(-90 * day))
        XCTAssertFalse(ask(asked, version: "1.3.1"))
        XCTAssertTrue(ask(asked, version: "1.3.2"))
    }

    func test_thirtyDayCooldownAcrossVersions() {
        let asked = ReviewPromptPolicy.State(successfulTests: 9, lastPromptVersion: "1.3.1",
                                             lastPromptAt: now.addingTimeInterval(-29 * day))
        XCTAssertFalse(ask(asked, version: "1.3.2"))
        XCTAssertTrue(ask(asked, version: "1.3.2", at: now.addingTimeInterval(1 * day)))
    }

    func test_storeRoundTrip() {
        let suite = "ReviewPromptPolicyTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = ReviewPromptStore(defaults: defaults)
        XCTAssertEqual(store.state, .init())
        store.recordSuccessfulTest(); store.recordSuccessfulTest()
        store.recordPrompt(version: "1.3.1", at: now)
        XCTAssertEqual(store.state, .init(successfulTests: 2, lastPromptVersion: "1.3.1", lastPromptAt: now))
    }
}

@MainActor
final class ReviewPromptViewModelTests: XCTestCase {
    private func makeVM(adShown: Bool, successfulTests: Int, download: Double = 80, upload: Double = 20)
        -> (SpeedTestViewModel, () -> Int) {
        let vm = SpeedTestViewModel()
        vm.cardsDelayNs = 5_000_000
        vm.interstitialDelayNs = 5_000_000
        vm.presentInterstitial = { adShown }
        let defaults = UserDefaults(suiteName: "ReviewPromptViewModelTests.\(UUID().uuidString)")!
        vm.reviewStore = ReviewPromptStore(defaults: defaults)
        for _ in 0..<successfulTests { vm.reviewStore.recordSuccessfulTest() }
        vm.appVersion = "1.3.1"
        var reviews = 0
        vm.requestReview = { reviews += 1 }
        vm.lastResult = SpeedTestResult(downloadSpeed: download, uploadSpeed: upload, ping: 12, jitter: 2,
                                        ssid: "", isp: "", ipAddress: "")
        vm.phase = .completed
        return (vm, { reviews })
    }

    func test_promptsAfterCardsWhenNoAd() async {
        let (vm, reviews) = makeVM(adShown: false, successfulTests: 3)
        await vm.finishPresentation(runID: vm.beginRun())
        XCTAssertEqual(reviews(), 1)
        XCTAssertEqual(vm.reviewStore.state.lastPromptVersion, "1.3.1")
        // Aynı sürümde ikinci kez sorulmaz.
        await vm.finishPresentation(runID: vm.beginRun())
        XCTAssertEqual(reviews(), 1)
    }

    func test_skipsWhenInterstitialShown() async {
        let (vm, reviews) = makeVM(adShown: true, successfulTests: 3)
        await vm.finishPresentation(runID: vm.beginRun())
        XCTAssertEqual(reviews(), 0)
        XCTAssertNil(vm.reviewStore.state.lastPromptAt)
    }

    func test_skipsFailedOrSlowResult() async {
        let (failed, r1) = makeVM(adShown: false, successfulTests: 5, download: 0)
        await failed.finishPresentation(runID: failed.beginRun())
        XCTAssertEqual(r1(), 0)
        let (slow, r2) = makeVM(adShown: false, successfulTests: 5, download: 4)
        await slow.finishPresentation(runID: slow.beginRun())
        XCTAssertEqual(r2(), 0)
    }
}

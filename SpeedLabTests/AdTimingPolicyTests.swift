import XCTest
@testable import SpeedLab

final class InterstitialPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Varsayılan ayarla 1.3.2 ile birebir: 3 test ve 90 sn.
    func test_defaultsRequireThreeTestsAndNinetySeconds() {
        let d = RemoteAdConfig.defaults
        XCTAssertFalse(InterstitialPolicy.shouldShow(testsSinceLast: 2, lastShownAt: nil, now: now, config: d))
        XCTAssertTrue(InterstitialPolicy.shouldShow(testsSinceLast: 3, lastShownAt: nil, now: now, config: d))
        XCTAssertFalse(InterstitialPolicy.shouldShow(testsSinceLast: 3, lastShownAt: now.addingTimeInterval(-89), now: now, config: d))
        XCTAssertTrue(InterstitialPolicy.shouldShow(testsSinceLast: 3, lastShownAt: now.addingTimeInterval(-90), now: now, config: d))
    }

    func test_remoteValuesAreUsed() {
        var c = RemoteAdConfig.defaults
        c.interstitialEveryNTests = 5
        c.interstitialMinSeconds = 300
        XCTAssertFalse(InterstitialPolicy.shouldShow(testsSinceLast: 4, lastShownAt: nil, now: now, config: c))
        XCTAssertTrue(InterstitialPolicy.shouldShow(testsSinceLast: 5, lastShownAt: nil, now: now, config: c))
        XCTAssertFalse(InterstitialPolicy.shouldShow(testsSinceLast: 5, lastShownAt: now.addingTimeInterval(-299), now: now, config: c))
        XCTAssertTrue(InterstitialPolicy.shouldShow(testsSinceLast: 5, lastShownAt: now.addingTimeInterval(-300), now: now, config: c))
    }
}

final class AppOpenAdPolicyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: TimeInterval = 3600

    /// Her şey uygun: gösterilir.
    private func ok() -> AppOpenAdPolicy.Context {
        AppOpenAdPolicy.Context(
            enabled: true, adsReady: true, onboardingDone: true, returningFromBackground: true,
            speedTestInProgress: false, modalPresented: false,
            lastAppOpenShownAt: nil, lastInterstitialAt: nil, lastReviewPromptAt: nil, lastShareAt: nil,
            now: now)
    }

    func test_showsWhenAllConditionsMet() {
        XCTAssertTrue(AppOpenAdPolicy.shouldShow(ok()))
    }

    func test_disabledByRemoteConfig() {
        var c = ok(); c.enabled = false
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
    }

    func test_waitsForConsentAndATT() {
        var c = ok(); c.adsReady = false
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
    }

    func test_notDuringOnboarding() {
        var c = ok(); c.onboardingDone = false
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
    }

    func test_notOnColdLaunch() {
        var c = ok(); c.returningFromBackground = false
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
    }

    func test_notDuringSpeedTest() {
        var c = ok(); c.speedTestInProgress = true
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
    }

    func test_notWhileModalOpen() {
        var c = ok(); c.modalPresented = true
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
    }

    func test_fourHourMinimumInterval() {
        var c = ok()
        c.lastAppOpenShownAt = now.addingTimeInterval(-4 * hour + 1)
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
        c.lastAppOpenShownAt = now.addingTimeInterval(-4 * hour)
        XCTAssertTrue(AppOpenAdPolicy.shouldShow(c))
    }

    func test_notRightAfterInterstitialReviewOrShare() {
        let justNow = now.addingTimeInterval(-60)
        let longAgo = now.addingTimeInterval(-AppOpenAdPolicy.recentActivityWindow)

        var c = ok(); c.lastInterstitialAt = justNow
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
        c.lastInterstitialAt = longAgo
        XCTAssertTrue(AppOpenAdPolicy.shouldShow(c))

        c = ok(); c.lastReviewPromptAt = justNow
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
        c.lastReviewPromptAt = longAgo
        XCTAssertTrue(AppOpenAdPolicy.shouldShow(c))

        c = ok(); c.lastShareAt = justNow
        XCTAssertFalse(AppOpenAdPolicy.shouldShow(c))
        c.lastShareAt = longAgo
        XCTAssertTrue(AppOpenAdPolicy.shouldShow(c))
    }

    func test_loadedAdExpiresAfterFourHours() {
        XCTAssertTrue(AppOpenAdPolicy.isExpired(loadedAt: nil, now: now))
        XCTAssertFalse(AppOpenAdPolicy.isExpired(loadedAt: now, now: now))
        XCTAssertFalse(AppOpenAdPolicy.isExpired(loadedAt: now.addingTimeInterval(-4 * hour + 1), now: now))
        XCTAssertTrue(AppOpenAdPolicy.isExpired(loadedAt: now.addingTimeInterval(-4 * hour), now: now))
    }
}

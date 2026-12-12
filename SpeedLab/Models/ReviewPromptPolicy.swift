import Foundation

/// Uygulama içi puan isteğinin ne zaman gösterileceğine karar veren saf kural.
/// Yan etkisi yok; sayaçlar `ReviewPromptStore`'da durur.
enum ReviewPromptPolicy {
    /// Bu kadar başarılı testten sonra sorulur (bu test dahil).
    static let minSuccessfulTests = 3
    /// "İyi sonuç" eşiği: indirme hızı en az bu kadar Mbps.
    static let minGoodDownloadMbps: Double = 10
    /// İki istek arasında en az bu kadar süre (30 gün).
    static let cooldown: TimeInterval = 30 * 24 * 60 * 60

    struct State: Equatable {
        var successfulTests: Int = 0
        var lastPromptVersion: String?
        var lastPromptAt: Date?
    }

    /// Ölçüm başarılı mı: indirme ve yükleme sıfırdan büyük, sayısal.
    static func isSuccessful(downloadMbps: Double, uploadMbps: Double) -> Bool {
        downloadMbps.isFinite && uploadMbps.isFinite && downloadMbps > 0 && uploadMbps > 0
    }

    static func isGood(downloadMbps: Double) -> Bool {
        downloadMbps.isFinite && downloadMbps >= minGoodDownloadMbps
    }

    /// - Parameters:
    ///   - state: başarılı test sayısı bu testi zaten içermeli.
    ///   - interstitialShown: aynı test sonunda geçiş reklamı gösterildiyse puan isteği atlanır.
    static func shouldPrompt(
        state: State,
        testSucceeded: Bool,
        downloadMbps: Double,
        interstitialShown: Bool,
        appVersion: String,
        now: Date
    ) -> Bool {
        guard testSucceeded, !interstitialShown else { return false }
        guard isGood(downloadMbps: downloadMbps) else { return false }
        guard state.successfulTests >= minSuccessfulTests else { return false }
        if state.lastPromptVersion == appVersion { return false }
        if let last = state.lastPromptAt, now.timeIntervalSince(last) < cooldown { return false }
        return true
    }
}

/// Puan isteği sayaçları (UserDefaults). Testlerde ayrı bir suite verilir.
final class ReviewPromptStore {
    private let defaults: UserDefaults
    private enum Key {
        static let successfulTests = "review.successfulTests"
        static let lastPromptVersion = "review.lastPromptVersion"
        static let lastPromptAt = "review.lastPromptAt"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var state: ReviewPromptPolicy.State {
        let ts = defaults.double(forKey: Key.lastPromptAt)
        return ReviewPromptPolicy.State(
            successfulTests: defaults.integer(forKey: Key.successfulTests),
            lastPromptVersion: defaults.string(forKey: Key.lastPromptVersion),
            lastPromptAt: ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        )
    }

    func recordSuccessfulTest() {
        defaults.set(defaults.integer(forKey: Key.successfulTests) + 1, forKey: Key.successfulTests)
    }

    func recordPrompt(version: String, at date: Date) {
        defaults.set(version, forKey: Key.lastPromptVersion)
        defaults.set(date.timeIntervalSince1970, forKey: Key.lastPromptAt)
    }

    static var currentAppVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }
}

import Foundation

/// Geçiş reklamı sıklık sınırı (saf kural). Varsayılan ayarla 1.3.2 ile aynı: 3 test + 90 sn.
enum InterstitialPolicy {
    /// - Parameter testsSinceLast: bu test dahil, son reklamdan beri biten test sayısı.
    static func shouldShow(testsSinceLast: Int, lastShownAt: Date?, now: Date, config: RemoteAdConfig) -> Bool {
        let enoughTests = testsSinceLast >= config.interstitialEveryNTests
        let enoughTime = lastShownAt.map { now.timeIntervalSince($0) >= config.interstitialMinInterval } ?? true
        return enoughTests && enoughTime
    }
}

/// Uygulama açılış reklamının (App Open) ne zaman gösterileceğine karar veren saf kural.
enum AppOpenAdPolicy {
    /// İki açılış reklamı arasında en az 4 saat.
    static let minInterval: TimeInterval = 4 * 60 * 60
    /// Yüklenen reklam 4 saatte bayatlar (Google önerisi).
    static let adExpiry: TimeInterval = 4 * 60 * 60
    /// Geçiş reklamı, puan isteği ya da paylaşım bu kadar yakın zamandaysa gösterilmez.
    static let recentActivityWindow: TimeInterval = 5 * 60

    struct Context: Equatable {
        /// Uzak ayar: appOpenEnabled.
        var enabled: Bool
        /// UMP onayı + ATT + SDK başlatma tamamlandı.
        var adsReady: Bool
        /// Tanıtım ekranları geçildi.
        var onboardingDone: Bool
        /// Bu öne geliş, arka plandan dönüş mü (soğuk açılış değil).
        var returningFromBackground: Bool
        var speedTestInProgress: Bool
        /// Ekranda modal bir şey açık mı (paylaşım sayfası, onay formu, başka reklam).
        var modalPresented: Bool
        var lastAppOpenShownAt: Date?
        var lastInterstitialAt: Date?
        var lastReviewPromptAt: Date?
        var lastShareAt: Date?
        var now: Date
    }

    static func shouldShow(_ c: Context) -> Bool {
        guard c.enabled, c.adsReady, c.onboardingDone else { return false }
        guard c.returningFromBackground else { return false }
        guard !c.speedTestInProgress, !c.modalPresented else { return false }
        if let last = c.lastAppOpenShownAt, c.now.timeIntervalSince(last) < minInterval { return false }
        for recent in [c.lastInterstitialAt, c.lastReviewPromptAt, c.lastShareAt] {
            if let at = recent, c.now.timeIntervalSince(at) < recentActivityWindow { return false }
        }
        return true
    }

    /// Yüklenme zamanı yoksa ya da 4 saati geçtiyse reklam kullanılmaz, yenisi yüklenir.
    static func isExpired(loadedAt: Date?, now: Date) -> Bool {
        guard let loadedAt else { return true }
        return now.timeIntervalSince(loadedAt) >= adExpiry
    }
}

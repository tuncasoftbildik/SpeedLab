import Foundation
import GoogleMobileAds
import UserMessagingPlatform
import UIKit

@MainActor
class AdManager: NSObject, ObservableObject, GADFullScreenContentDelegate {
    static let shared = AdManager()

    // Ad Unit IDs
    static let bannerAdUnitID = "ca-app-pub-3770969986981001/3125134660"
    static let interstitialAdUnitID = "ca-app-pub-3770969986981001/6092312428"
    // TODO gerçek AdMob App Open birimi: şimdilik Google'ın App Open TEST kimliği.
    // Yayın öncesi AdMob'da oluşturulan gerçek birim kimliği yalnız buraya yazılır.
    static let appOpenAdUnitID = "ca-app-pub-3940256099942544/5575463023"

    /// Uzak reklam ayarı (docs/reklam.json). Açılışta önbellek ya da gömülü varsayılanla başlar;
    /// geçiş reklamı sıklığı ve banner/açılış reklamı anahtarları buradan okunur.
    @Published private(set) var config: RemoteAdConfig
    private let configStore: RemoteAdConfigStore

    /// Onay (UMP) + ATT + SDK başlatma tamamlandı; banner ve geçiş reklamı yalnız bundan sonra yüklenir.
    @Published private(set) var adsReady = false
    @Published var interstitialReady = false
    private var interstitialAd: GADInterstitialAd?
    private var testsSinceLastInterstitial = 0
    private var lastInterstitialAt: Date?
    private var startInProgress = false
    private var configRefreshInProgress = false

    // App Open
    private var appOpenAd: GADAppOpenAd?
    private var appOpenLoadedAt: Date?
    private var appOpenLoading = false
    private var appOpenPresenting = false
    private var wentToBackground = false
    private static let lastAppOpenShownKey = "ads.appOpen.lastShownAt"
    /// Hız testi başlangıcından bitiş sunumu (kartlar + geçiş reklamı) sonuna kadar true.
    var speedTestInProgress = false
    private var lastReviewPromptAt: Date?
    private var lastShareAt: Date?

    init(configStore: RemoteAdConfigStore = RemoteAdConfigStore()) {
        self.configStore = configStore
        self.config = configStore.current
        super.init()
    }

    // MARK: - Uzak ayar

    /// Açılışta bir kez çağrılır: ≈3 sn zaman aşımıyla indirir; başarılıysa önbelleğe alır ve uygular.
    /// Başarısızsa önbellekteki (o da yoksa gömülü) ayar geçerli kalır.
    func refreshRemoteConfig() async {
        guard !configRefreshInProgress else { return }
        configRefreshInProgress = true
        defer { configRefreshInProgress = false }
        guard let data = await RemoteAdConfigLoader.fetch(), configStore.storeIfValid(data) else { return }
        config = configStore.current
        if config.appOpenEnabled { loadAppOpenAdIfNeeded() } else { discardAppOpenAd() }
    }

    /// Sıra: UMP onay formu (gerekiyorsa) → ATT → GADMobileAds.start → reklam yükleme.
    func startAdsFlow() async {
        guard !adsReady, !startInProgress else { return }
        startInProgress = true
        defer { startInProgress = false }

        await gatherConsent()
        _ = await TrackingManager.requestAuthorizationIfNeeded()

        guard UMPConsentInformation.sharedInstance.canRequestAds else { return }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            GADMobileAds.sharedInstance().start { _ in cont.resume() }
        }
        adsReady = true
        loadInterstitial()
        loadAppOpenAdIfNeeded()
    }

    private func gatherConsent() async {
        let params = UMPRequestParameters()
        params.tagForUnderAgeOfConsent = false
        do {
            try await UMPConsentInformation.sharedInstance.requestConsentInfoUpdate(with: params)
            if let root = Self.rootViewController() {
                try await UMPConsentForm.loadAndPresentIfRequired(from: root)
            }
        } catch {
            // Onay bilgisi alınamadıysa canRequestAds önceki oturumun durumunu yansıtır.
        }
    }

    /// Ayarlar'dan gizlilik seçeneklerini yeniden açmak gerekiyorsa (AB/UK).
    var privacyOptionsRequired: Bool {
        UMPConsentInformation.sharedInstance.privacyOptionsRequirementStatus == .required
    }

    func presentPrivacyOptions() async {
        guard let root = Self.rootViewController() else { return }
        try? await UMPConsentForm.presentPrivacyOptionsForm(from: root)
    }

    static func rootViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var vc = scene?.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene?.windows.first?.rootViewController
        while let presented = vc?.presentedViewController { vc = presented }
        return vc
    }

    // MARK: - Interstitial

    func loadInterstitial() {
        guard adsReady else { return }
        GADInterstitialAd.load(
            withAdUnitID: Self.interstitialAdUnitID,
            request: GADRequest()
        ) { [weak self] ad, error in
            Task { @MainActor in
                if let ad {
                    self?.interstitialAd = ad
                    self?.interstitialReady = true
                }
            }
        }
    }

    /// Test bitince çağrılır; her test değil, sıklık sınırı dolunca gösterir.
    /// Reklam bu çağrıda gösterildiyse true döner (puan isteği o sefer atlanır).
    @discardableResult
    func showInterstitialIfNeeded() -> Bool {
        guard adsReady else { return false }
        testsSinceLastInterstitial += 1
        guard InterstitialPolicy.shouldShow(
            testsSinceLast: testsSinceLastInterstitial,
            lastShownAt: lastInterstitialAt,
            now: Date(),
            config: config
        ) else { return false }

        guard let ad = interstitialAd else {
            loadInterstitial()
            return false
        }
        guard let root = Self.rootViewController() else { return false }
        ad.present(fromRootViewController: root)

        testsSinceLastInterstitial = 0
        lastInterstitialAt = Date()
        interstitialAd = nil
        interstitialReady = false
        loadInterstitial()
        return true
    }

    // MARK: - App Open (uygulama açılış reklamı)

    /// Puan isteği gösterildi; açılış reklamı kısa süre bekler.
    func notePromptShown() { lastReviewPromptAt = Date() }
    /// Paylaşım sayfası açıldı (başka uygulamaya geçip dönüşte reklam çıkmasın).
    func noteShareSheetShown() { lastShareAt = Date() }

    /// scenePhase .background: bir sonraki .active "arka plandan dönüş" sayılır.
    func appDidEnterBackground() {
        wentToBackground = true
    }

    /// scenePhase .active: yalnız arka plandan dönüşte ve kurallar uygunsa açılış reklamını gösterir.
    /// Soğuk açılışta (wentToBackground false) hiçbir şey göstermez; onay ekranlarıyla çakışmaz.
    func appDidBecomeActive(onboardingDone: Bool) {
        let returning = wentToBackground
        wentToBackground = false
        guard returning else { return }
        guard !appOpenPresenting else { return }

        let now = Date()
        let root = Self.rootViewController()
        let context = AppOpenAdPolicy.Context(
            enabled: config.appOpenEnabled,
            adsReady: adsReady,
            onboardingDone: onboardingDone,
            returningFromBackground: returning,
            speedTestInProgress: speedTestInProgress,
            modalPresented: root?.presentingViewController != nil || root == nil,
            lastAppOpenShownAt: lastAppOpenShownAt,
            lastInterstitialAt: lastInterstitialAt,
            lastReviewPromptAt: lastReviewPromptAt,
            lastShareAt: lastShareAt,
            now: now
        )
        guard AppOpenAdPolicy.shouldShow(context) else {
            loadAppOpenAdIfNeeded()
            return
        }
        guard let ad = appOpenAd, !AppOpenAdPolicy.isExpired(loadedAt: appOpenLoadedAt, now: now), let root else {
            // Hazır değil ya da bayat: bu sefer gösterme, bir sonraki dönüş için yükle.
            discardAppOpenAd()
            loadAppOpenAdIfNeeded()
            return
        }
        appOpenPresenting = true
        ad.fullScreenContentDelegate = self
        ad.present(fromRootViewController: root)
        lastAppOpenShownAt = now
        appOpenAd = nil
        appOpenLoadedAt = nil
    }

    private var lastAppOpenShownAt: Date? {
        get {
            let ts = UserDefaults.standard.double(forKey: Self.lastAppOpenShownKey)
            return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
        }
        set {
            UserDefaults.standard.set(newValue?.timeIntervalSince1970 ?? 0, forKey: Self.lastAppOpenShownKey)
        }
    }

    private func loadAppOpenAdIfNeeded() {
        guard adsReady, config.appOpenEnabled, !appOpenLoading else { return }
        if appOpenAd != nil, !AppOpenAdPolicy.isExpired(loadedAt: appOpenLoadedAt, now: Date()) { return }
        discardAppOpenAd()
        appOpenLoading = true
        GADAppOpenAd.load(withAdUnitID: Self.appOpenAdUnitID, request: GADRequest()) { [weak self] ad, _ in
            Task { @MainActor in
                guard let self else { return }
                self.appOpenLoading = false
                guard let ad, self.config.appOpenEnabled else { return }
                self.appOpenAd = ad
                self.appOpenLoadedAt = Date()
            }
        }
    }

    private func discardAppOpenAd() {
        appOpenAd = nil
        appOpenLoadedAt = nil
    }

    // MARK: - GADFullScreenContentDelegate (yalnız açılış reklamı için atanır)

    nonisolated func adDidDismissFullScreenContent(_ ad: GADFullScreenPresentingAd) {
        Task { @MainActor in
            self.appOpenPresenting = false
            self.loadAppOpenAdIfNeeded()
        }
    }

    nonisolated func ad(_ ad: GADFullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Task { @MainActor in
            self.appOpenPresenting = false
            self.loadAppOpenAdIfNeeded()
        }
    }
}

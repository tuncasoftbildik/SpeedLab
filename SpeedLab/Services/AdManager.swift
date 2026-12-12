import Foundation
import GoogleMobileAds
import UserMessagingPlatform
import UIKit

@MainActor
class AdManager: NSObject, ObservableObject {
    static let shared = AdManager()

    // Ad Unit IDs
    static let bannerAdUnitID = "ca-app-pub-3770969986981001/3125134660"
    static let interstitialAdUnitID = "ca-app-pub-3770969986981001/6092312428"

    /// Geçiş reklamı sıklık sınırı: en az bu kadar test ve bu kadar süre arayla.
    static let interstitialEveryNTests = 3
    static let interstitialMinInterval: TimeInterval = 90

    /// Onay (UMP) + ATT + SDK başlatma tamamlandı; banner ve geçiş reklamı yalnız bundan sonra yüklenir.
    @Published private(set) var adsReady = false
    @Published var interstitialReady = false
    private var interstitialAd: GADInterstitialAd?
    private var testsSinceLastInterstitial = 0
    private var lastInterstitialAt: Date?
    private var startInProgress = false

    override init() {
        super.init()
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
        let enoughTests = testsSinceLastInterstitial >= Self.interstitialEveryNTests
        let enoughTime = lastInterstitialAt.map { Date().timeIntervalSince($0) >= Self.interstitialMinInterval } ?? true
        guard enoughTests, enoughTime else { return false }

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
}

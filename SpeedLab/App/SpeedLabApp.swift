import SwiftUI
import GoogleMobileAds

@main
struct SpeedLabApp: App {
    @StateObject private var speedTestVM = SpeedTestViewModel()
    @StateObject private var wifiVM = WiFiViewModel()
    @StateObject private var historyVM = HistoryViewModel()
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue
    @Environment(\.scenePhase) private var scenePhase
    @State private var attCompleted = false

    var body: some Scene {
        WindowGroup {
            Group {
                if hasSeenOnboarding {
                    MainTabView()
                        .environmentObject(speedTestVM)
                        .environmentObject(wifiVM)
                        .environmentObject(historyVM)
                } else {
                    OnboardingView()
                }
            }
            .preferredColorScheme(AppearanceSetting(rawValue: appearance)?.colorScheme)
            .task {
                // Uzak reklam ayarı onay akışını beklemeden, ≈3 sn zaman aşımıyla çekilir.
                Task { await AdManager.shared.refreshRemoteConfig() }
                await requestATTAndConfigureAds()
            }
            .onChange(of: scenePhase) { newPhase in
                switch newPhase {
                case .background:
                    AdManager.shared.appDidEnterBackground()
                case .active:
                    // Açılış reklamı yalnız arka plandan dönüşte; soğuk açılışta AdManager hiçbir şey yapmaz.
                    AdManager.shared.appDidBecomeActive(onboardingDone: hasSeenOnboarding)
                    Task { await requestATTAndConfigureAds() }
                default:
                    break
                }
            }
        }
    }

    /// UMP consent → ATT prompt → AdMob start; ads load only after this.
    /// Apple requires the app to be foreground-active; we additionally
    /// delay slightly so the window has finished presenting (otherwise
    /// iOS can silently suppress the prompt on cold launches).
    private func requestATTAndConfigureAds() async {
        guard !attCompleted else { return }
        guard UIApplication.shared.applicationState == .active else { return }

        // Allow root window scene to fully present before showing the
        // system permission alert. Without this, the prompt is
        // occasionally dropped on cold-launch and the reviewer never
        // sees it (Guideline 5.1.2(i)).
        try? await Task.sleep(nanoseconds: 700_000_000)
        guard UIApplication.shared.applicationState == .active else { return }

        attCompleted = true
        await AdManager.shared.startAdsFlow()
    }
}

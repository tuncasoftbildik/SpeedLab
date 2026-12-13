import Foundation
import StoreKit
import SwiftUI
import UIKit

@MainActor
class SpeedTestViewModel: ObservableObject {
    @Published var phase: SpeedTestPhase = .idle
    @Published var currentSpeed: Double = 0
    @Published var downloadSpeed: Double = 0
    @Published var uploadSpeed: Double = 0
    @Published var ping: Double = 0
    @Published var jitter: Double = 0
    @Published var progress: Double = 0
    @Published var gaugeValue: Double = 0
    @Published var networkInfo = NetworkInfo()
    @Published var lastResult: SpeedTestResult?
    @Published var showCompletionEffect = false
    @Published var downloadSamples = SampleBuffer()
    @Published var uploadSamples = SampleBuffer()
    @Published var connectionKind: ConnectionKind?
    @Published var packetLoss: Double?
    /// Sonuç kartları kadranın altından kayarak gelir (bitişten 0.8 sn sonra).
    @Published var showResultCards = false

    /// Bitiş → kartlar → interstitial zamanlaması (spec: 0.8 sn + 1.5 sn). Testlerde kısaltılır.
    var cardsDelayNs: UInt64 = 800_000_000
    var interstitialDelayNs: UInt64 = 1_500_000_000
    /// Reklam sunumu; gösterildiyse true döner. Testlerde sayaçla değiştirilir.
    var presentInterstitial: () -> Bool = { AdManager.shared.showInterstitialIfNeeded() }
    /// Puan isteği sayaçları; testlerde ayrı UserDefaults suite'i verilir.
    var reviewStore = ReviewPromptStore()
    var appVersion: String = ReviewPromptStore.currentAppVersion
    var now: () -> Date = { Date() }
    /// StoreKit puan penceresi (sistem kendi kotasını da uygular). Testlerde sayaçla değiştirilir.
    var requestReview: () -> Void = {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        if let scene {
            AppStore.requestReview(in: scene)
            AdManager.shared.notePromptShown()
        }
    }
    /// Test sürüyor bilgisi (açılış reklamı test sırasında gösterilmez). Testlerde boş verilir.
    var setTestInProgress: (Bool) -> Void = { AdManager.shared.speedTestInProgress = $0 }

    /// Her testin koşu kimliği: bitiş dizisi (kartlar, reklam) yalnız kendi koşusu hâlâ güncelse ilerler.
    private var runID = UUID()

    @discardableResult
    func beginRun() -> UUID { runID = UUID(); return runID }
    func invalidateRun() { runID = UUID() }

    /// İbre bekler → kartlar kayar → interstitial ya da puan isteği (ikisi aynı anda asla).
    /// Yeni test başladıysa ya da faz değiştiyse sessizce çıkar.
    func finishPresentation(runID id: UUID) async {
        try? await Task.sleep(nanoseconds: cardsDelayNs)
        guard id == runID, phase == .completed else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { showResultCards = true }
        try? await Task.sleep(nanoseconds: interstitialDelayNs)
        guard id == runID, phase == .completed else { return }
        let adShown = presentInterstitial()
        requestReviewIfAppropriate(interstitialShown: adShown)
    }

    /// Kuralı (ReviewPromptPolicy) son sonuca uygular; uygunsa isteği kaydedip gösterir.
    func requestReviewIfAppropriate(interstitialShown: Bool) {
        guard let result = lastResult else { return }
        let succeeded = ReviewPromptPolicy.isSuccessful(
            downloadMbps: result.downloadSpeed, uploadMbps: result.uploadSpeed)
        let at = now()
        guard ReviewPromptPolicy.shouldPrompt(
            state: reviewStore.state,
            testSucceeded: succeeded,
            downloadMbps: result.downloadSpeed,
            interstitialShown: interstitialShown,
            appVersion: appVersion,
            now: at
        ) else { return }
        reviewStore.recordPrompt(version: appVersion, at: at)
        requestReview()
    }

    private let speedService = SpeedTestService()
    private let networkService = NetworkService()
    private let historyService = HistoryService()
    private var isRunning = false

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    private func hapticNotification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }

    func startTest() async {
        guard !isRunning else { return }
        isRunning = true
        setTestInProgress(true)
        let myRun = beginRun()
        resetValues()
        haptic(.medium)

        // Ağ bilgilerini al
        let _ = await networkService.requestLocationPermission()
        networkInfo = await networkService.getNetworkInfo()
        connectionKind = networkService.getConnectionKind()

        // 1. Ping testi
        phase = .testingPing
        haptic(.light)
        withAnimation(.easeInOut(duration: 0.3)) { progress = 0.1 }

        let pingResult = await speedService.measurePing()
        withAnimation(.spring(response: 0.5)) {
            ping = pingResult.ping
            jitter = pingResult.jitter
            packetLoss = pingResult.loss
            progress = 0.2
        }

        // 2. Download testi
        phase = .testingDownload
        haptic(.light)
        let dl = await speedService.measureDownload { [weak self] p, speed in
            Task { @MainActor in
                guard let self else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    self.progress = 0.2 + p * 0.4
                    self.currentSpeed = speed
                    self.downloadSpeed = speed
                    self.gaugeValue = GaugeScale.fraction(speed)
                    self.downloadSamples.append(speed)
                }
            }
        }
        withAnimation(.spring(response: 0.5)) {
            downloadSpeed = dl
            currentSpeed = dl
            gaugeValue = GaugeScale.fraction(dl)
            progress = 0.6
        }

        // 3. Upload testi
        phase = .testingUpload
        haptic(.light)
        withAnimation(.easeInOut(duration: 0.2)) {
            gaugeValue = 0
            currentSpeed = 0
        }

        let ul = await speedService.measureUpload { [weak self] p, speed in
            Task { @MainActor in
                guard let self else { return }
                withAnimation(.easeInOut(duration: 0.15)) {
                    self.progress = 0.6 + p * 0.35
                    self.currentSpeed = speed
                    self.uploadSpeed = speed
                    self.gaugeValue = GaugeScale.fraction(speed)
                    self.uploadSamples.append(speed)
                }
            }
        }
        withAnimation(.spring(response: 0.5)) {
            uploadSpeed = ul
            currentSpeed = ul
            gaugeValue = GaugeScale.fraction(ul)
            progress = 1.0
        }

        // Sonuç
        phase = .completed
        hapticNotification(.success)
        withAnimation(.spring(response: 0.6)) {
            showCompletionEffect = true
        }
        let result = SpeedTestResult(
            downloadSpeed: downloadSpeed,
            uploadSpeed: uploadSpeed,
            ping: ping,
            jitter: jitter,
            ssid: networkInfo.ssid,
            isp: networkInfo.isp,
            ipAddress: networkInfo.ipAddress,
            downloadSamples: downloadSamples.values,
            uploadSamples: uploadSamples.values,
            connectionType: connectionKind?.rawValue,
            carrier: networkInfo.isp
        )
        lastResult = result
        historyService.save(result)
        if ReviewPromptPolicy.isSuccessful(downloadMbps: result.downloadSpeed, uploadMbps: result.uploadSpeed) {
            reviewStore.recordSuccessfulTest()
        }
        isRunning = false

        // İbre son değerde bekler → kartlar kayar → interstitial (sıklık sınırlı); yeni dokunuş gelirse iptal.
        await finishPresentation(runID: myRun)
        // Bu arada yeni test başladıysa bayrak onda kalır.
        if !isRunning { setTestInProgress(false) }
    }

    private func resetValues() {
        phase = .idle
        currentSpeed = 0
        downloadSpeed = 0
        uploadSpeed = 0
        ping = 0
        jitter = 0
        progress = 0
        gaugeValue = 0
        lastResult = nil
        showCompletionEffect = false
        showResultCards = false
        packetLoss = nil
        downloadSamples.reset()
        uploadSamples.reset()
    }
}

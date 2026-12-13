import XCTest
@testable import SpeedLab

@MainActor
final class SpeedTestViewModelTests: XCTestCase {
    private func makeVM() -> (SpeedTestViewModel, () -> Int) {
        let vm = SpeedTestViewModel()
        vm.cardsDelayNs = 20_000_000
        vm.interstitialDelayNs = 20_000_000
        var count = 0
        vm.presentInterstitial = { count += 1; return true }
        let suite = "SpeedTestViewModelTests.\(UUID().uuidString)"
        vm.reviewStore = ReviewPromptStore(defaults: UserDefaults(suiteName: suite)!)
        vm.requestReview = {}
        return (vm, { count })
    }

    /// Bitiş dizisi sırasında yeni test başlarsa (koşu kimliği değişir) eski dizi ne kart açar ne reklam gösterir.
    func test_staleRunShowsNeitherCardsNorAd() async {
        let (vm, ads) = makeVM()
        let id = vm.beginRun()
        vm.phase = .completed
        vm.invalidateRun()
        await vm.finishPresentation(runID: id)
        XCTAssertFalse(vm.showResultCards)
        XCTAssertEqual(ads(), 0)
    }

    func test_currentRunShowsCardsThenAd() async {
        let (vm, ads) = makeVM()
        let id = vm.beginRun()
        vm.phase = .completed
        await vm.finishPresentation(runID: id)
        XCTAssertTrue(vm.showResultCards)
        XCTAssertEqual(ads(), 1)
    }

    /// Kartlar açıldıktan sonra, reklam gecikmesi dolmadan faz değişirse reklam gösterilmez.
    /// Geniş zaman payı: kart 10 ms, faz değişimi 120 ms, reklam 500 ms.
    func test_phaseLeftCompletedCancelsAd() async {
        let (vm, ads) = makeVM()
        vm.cardsDelayNs = 10_000_000
        vm.interstitialDelayNs = 500_000_000
        let id = vm.beginRun()
        vm.phase = .completed
        Task { try? await Task.sleep(nanoseconds: 120_000_000); vm.phase = .testingPing }
        await vm.finishPresentation(runID: id)
        XCTAssertTrue(vm.showResultCards)
        XCTAssertEqual(ads(), 0)
    }

    /// Grafik ham değeri, ibre ve büyük rakam yumuşatılmış değeri alır.
    func test_liveSampleRawToGraphSmoothedToGauge() {
        let (vm, _) = makeVM()
        vm.phase = .testingDownload
        vm.applyLiveSample(TransferProgress(progress: 0.5, mbps: 100, timestamp: 10, transferElapsed: 1), upload: false)
        XCTAssertEqual(vm.downloadSamples.values, [100])
        XCTAssertEqual(vm.currentSpeed, 100 * GaugeSmoother.riseAlpha, accuracy: 1e-9)
        XCTAssertEqual(vm.downloadSpeed, vm.currentSpeed)
        XCTAssertEqual(vm.gaugeValue, GaugeScale.fraction(vm.currentSpeed), accuracy: 1e-12)
        XCTAssertEqual(vm.progress, 0.4, accuracy: 1e-9)

        // Tek ani düşüş: grafik 0 görür, ibre yavaş iner.
        let before = vm.currentSpeed
        vm.applyLiveSample(TransferProgress(progress: 0.6, mbps: 0, timestamp: 10.2, transferElapsed: 1.2), upload: false)
        XCTAssertEqual(vm.downloadSamples.values, [100, 0])
        XCTAssertGreaterThanOrEqual(vm.currentSpeed, before * 0.9 - 1e-9)
    }

    /// Faz bittikten sonra gelen gecikmiş bildirim ekrana oturmuş sonucu ezmez.
    func test_lateSampleAfterPhaseIgnored() {
        let (vm, _) = makeVM()
        vm.phase = .testingUpload
        vm.uploadSpeed = 42
        vm.applyLiveSample(TransferProgress(progress: 0.5, mbps: 5, timestamp: 1, transferElapsed: 1), upload: false)
        XCTAssertEqual(vm.uploadSpeed, 42)
        XCTAssertTrue(vm.downloadSamples.values.isEmpty)
        vm.phase = .completed
        vm.applyLiveSample(TransferProgress(progress: 0.5, mbps: 5, timestamp: 1, transferElapsed: 1), upload: true)
        XCTAssertEqual(vm.uploadSpeed, 42)
        XCTAssertTrue(vm.uploadSamples.values.isEmpty)
    }
}

import XCTest
@testable import SpeedLab

final class GaugeSmootherTests: XCTestCase {
    /// Isınma dışında (aktarımın 1. saniyesinden sonra) örnek besler.
    private func feed(_ s: inout GaugeSmoother, _ samples: [Double], start: TimeInterval = 0,
                      step: TimeInterval = 0.2, transferStart: TimeInterval = -1) -> [Double] {
        samples.enumerated().map { i, v in
            let t = start + Double(i) * step
            return s.update(sample: v, at: t, transferElapsed: t - transferStart)
        }
    }

    /// Sabit gerçek hızda ibre aşağı inmeden tırmanır, hedefi aşmaz ve 2 sn içinde %95'ine varır.
    func test_monotonicClimbToTarget() {
        var s = GaugeSmoother()
        let out = feed(&s, Array(repeating: 100, count: 10))
        for (a, b) in zip(out, out.dropFirst()) { XCTAssertLessThanOrEqual(a, b) }
        XCTAssertLessThanOrEqual(out.last!, 100)
        XCTAssertGreaterThan(out.last!, 95)
        XCTAssertGreaterThan(out.first!, 0)
    }

    /// Kademeli artan ham hızda yumuşatılmış değer de hiç düşmez.
    func test_risingRampNeverDrops() {
        var s = GaugeSmoother()
        let out = feed(&s, stride(from: 10.0, through: 200, by: 10).map { $0 })
        for (a, b) in zip(out, out.dropFirst()) { XCTAssertLessThanOrEqual(a, b) }
    }

    /// Tek ani düşüş (100 → 0) sınırlı iniş yapar: bir pencerede en çok %10.
    func test_singleDropIsBounded() {
        var s = GaugeSmoother()
        _ = feed(&s, Array(repeating: 100, count: 30))
        let before = s.value
        let after = s.update(sample: 0, at: 6.0, transferElapsed: 7.0)
        XCTAssertGreaterThanOrEqual(after, before * 0.9 - 1e-9)
        XCTAssertLessThan(after, before)
        // Sonra gerçek hız dönünce hızla toparlar.
        let back = s.update(sample: 100, at: 6.2, transferElapsed: 7.2)
        XCTAssertGreaterThan(back, after)
    }

    /// Yeni dosyanın ilk 0,5 sn'sindeki yavaş başlangıç değeri aşağı çekmez; yukarı çekebilir.
    func test_warmupSamplesDoNotPullDown() {
        var s = GaugeSmoother()
        _ = feed(&s, Array(repeating: 100, count: 20))
        let settled = s.value
        // Yeni aktarım t=4.0'da başladı: 0,2 ve 0,4 sn'deki düşük örnekler yok sayılır.
        XCTAssertEqual(s.update(sample: 2, at: 4.2, transferElapsed: 0.2), settled)
        XCTAssertEqual(s.update(sample: 5, at: 4.4, transferElapsed: 0.4), settled)
        // Isınmada yüksek örnek yukarı çeker.
        XCTAssertGreaterThan(s.update(sample: 300, at: 4.45, transferElapsed: 0.45), settled)
        // Isınma bitince düşüş yine işler (yavaşça).
        let high = s.value
        let after = s.update(sample: 10, at: 4.6, transferElapsed: 0.6)
        XCTAssertLessThan(after, high)
        XCTAssertGreaterThan(after, high * 0.9 - 1e-9)
    }

    /// Yok sayılan ısınma örneği zamanı ilerletir: ısınma sonrası ilk düşük örnek biriken dt ile sert inmez.
    func test_warmupAdvancesClock() {
        var s = GaugeSmoother()
        _ = feed(&s, Array(repeating: 100, count: 20)) // son örnek t=3.8
        let settled = s.value
        _ = s.update(sample: 1, at: 4.0, transferElapsed: 0.1)
        _ = s.update(sample: 1, at: 4.2, transferElapsed: 0.3)
        _ = s.update(sample: 1, at: 4.4, transferElapsed: 0.45)
        let after = s.update(sample: 0, at: 4.6, transferElapsed: 0.65)
        XCTAssertGreaterThanOrEqual(after, settled * 0.9 - 1e-9)
    }

    /// Aynı süre boyunca aynı sinyal: örnek aralığı 0,1 sn de olsa 0,2 sn de olsa sonuç aynı.
    func test_timeBasedIndependentOfSampleInterval() {
        var fine = GaugeSmoother(), coarse = GaugeSmoother()
        _ = fine.update(sample: 50, at: 0, transferElapsed: 1)
        _ = coarse.update(sample: 50, at: 0, transferElapsed: 1)
        for i in 1...20 { _ = fine.update(sample: 80, at: Double(i) * 0.1, transferElapsed: 1 + Double(i) * 0.1) }
        for i in 1...10 { _ = coarse.update(sample: 80, at: Double(i) * 0.2, transferElapsed: 1 + Double(i) * 0.2) }
        XCTAssertEqual(fine.value, coarse.value, accuracy: 1e-9)

        // Düşüşte de aynı.
        for i in 21...40 { _ = fine.update(sample: 10, at: Double(i) * 0.1, transferElapsed: 1 + Double(i) * 0.1) }
        for i in 11...20 { _ = coarse.update(sample: 10, at: Double(i) * 0.2, transferElapsed: 1 + Double(i) * 0.2) }
        XCTAssertEqual(fine.value, coarse.value, accuracy: 1e-9)
    }

    func test_alphaMatchesReferenceAtReferenceInterval() {
        XCTAssertEqual(GaugeSmoother.alpha(base: GaugeSmoother.riseAlpha, dt: GaugeSmoother.referenceInterval),
                       GaugeSmoother.riseAlpha, accuracy: 1e-12)
        XCTAssertEqual(GaugeSmoother.alpha(base: 0.4, dt: 0), 0)
        XCTAssertGreaterThan(GaugeSmoother.riseAlpha, GaugeSmoother.fallAlpha)
    }

    func test_resetReturnsToZeroAndClimbsAgain() {
        var s = GaugeSmoother()
        _ = feed(&s, Array(repeating: 100, count: 10))
        s.reset()
        XCTAssertEqual(s.value, 0)
        // Saat de sıfırlanır: ilk örnek bir başvuru aralığı sayılır, önceki zamandan dt türetilmez.
        let first = s.update(sample: 50, at: 100, transferElapsed: 2)
        XCTAssertEqual(first, 50 * GaugeSmoother.riseAlpha, accuracy: 1e-9)
    }

    func test_ignoresNonFiniteAndClampsNegative() {
        var s = GaugeSmoother()
        _ = feed(&s, Array(repeating: 100, count: 10))
        let v = s.value
        XCTAssertEqual(s.update(sample: .nan, at: 2.2, transferElapsed: 5), v)
        XCTAssertEqual(s.update(sample: .infinity, at: 2.4, transferElapsed: 5), v)
        XCTAssertGreaterThanOrEqual(s.update(sample: -50, at: 2.6, transferElapsed: 5), 0)
    }
}

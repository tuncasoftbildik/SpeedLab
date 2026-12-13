import Foundation

/// Kadran ibresi ve büyük hız rakamı için asimetrik, zaman tabanlı üstel yumuşatıcı.
///
/// - Yükselişte hızlı, düşüşte yavaş: ibre gerçek hıza doğru tırmanır, tek bir yavaş pencere onu çökertmez.
/// - Zaman tabanlı: katsayı iki örnek arasındaki süreye (dt) göre hesaplanır; örnek aralığı değişse de
///   aynı süre sonunda aynı değere varılır.
/// - Isınma: her yeni aktarımın (dosyanın) ilk `warmupDuration` saniyesindeki örnekler değeri AŞAĞI çekmez
///   (yeni bağlantının yavaş başlangıcı ibreyi sıfıra düşürmesin); yukarı çekebilir.
///
/// Ölçüm sonucunu değiştirmez; yalnız gösterimdir. Ham örnekler grafiğe ayrıca gider.
struct GaugeSmoother {
    /// Katsayıların tanımlandığı başvuru aralığı (ölçüm penceresi ≈ 0,2 sn).
    static let referenceInterval: TimeInterval = 0.2
    /// Yükselişte başvuru aralığı başına katsayı: farkın %40'ı kapanır (zaman sabiti ≈ 0,39 sn).
    static let riseAlpha: Double = 0.4
    /// Düşüşte başvuru aralığı başına katsayı: farkın %10'u kapanır (zaman sabiti ≈ 1,9 sn).
    static let fallAlpha: Double = 0.1
    /// Her yeni aktarımın başında düşüşün yok sayıldığı ısınma süresi.
    static let warmupDuration: TimeInterval = 0.5
    /// Uzun bir aradan sonra tek örneğin değeri bir anda sürüklememesi için dt üst sınırı.
    static let maxStep: TimeInterval = 1.0

    private(set) var value: Double = 0
    private var lastTime: TimeInterval?

    /// `dt` saniyede kapanan fark oranı: 1 − (1 − α)^(dt / başvuru aralığı).
    static func alpha(base: Double, dt: TimeInterval) -> Double {
        guard dt > 0 else { return 0 }
        return 1 - pow(1 - base, dt / referenceInterval)
    }

    /// Yeni ham örneği işler ve yumuşatılmış değeri döndürür.
    /// - Parameters:
    ///   - sample: ham anlık hız (Mbps)
    ///   - time: örneğin zamanı (sn, monoton)
    ///   - transferElapsed: örneğin ait olduğu aktarımın başından beri geçen süre (sn)
    @discardableResult
    mutating func update(sample: Double, at time: TimeInterval, transferElapsed: TimeInterval) -> Double {
        guard sample.isFinite, time.isFinite else { return value }
        let target = max(0, sample)
        // İlk örnek: önceki zaman yok, bir başvuru aralığı geçmiş say (sıfırdan tırmanış başlasın).
        let rawDt = lastTime.map { time - $0 } ?? Self.referenceInterval
        let dt = min(max(rawDt, 0), Self.maxStep)
        lastTime = time

        if target < value && transferElapsed < Self.warmupDuration {
            return value // ısınma örneği aşağı çekmez
        }
        let base = target >= value ? Self.riseAlpha : Self.fallAlpha
        value += (target - value) * Self.alpha(base: base, dt: dt)
        return value
    }

    mutating func reset() {
        value = 0
        lastTime = nil
    }
}

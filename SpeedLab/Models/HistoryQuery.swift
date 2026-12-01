import Foundation

enum HistoryRange: String, CaseIterable {
    case day, week, month

    var seconds: TimeInterval {
        switch self {
        case .day: return 86_400
        case .week: return 7 * 86_400
        case .month: return 30 * 86_400
        }
    }

    var localizationKey: String { "range_\(rawValue)" }
}

/// Geçmiş grafiği için filtre: tarih artan sırada döner.
enum HistoryQuery {
    /// Tür ve sağlayıcı filtresi; sırayı korur (liste ve grafik ortak kullanır).
    static func narrow(_ results: [SpeedTestResult], kind: ConnectionKind?, carrier: String?) -> [SpeedTestResult] {
        var xs = results
        if let kind { xs = xs.filter { $0.effectiveKind == kind } }
        if let carrier, !carrier.isEmpty { xs = xs.filter { ($0.carrier ?? $0.isp) == carrier } }
        return xs
    }

    static func filter(_ results: [SpeedTestResult], kind: ConnectionKind?, carrier: String?,
                       range: HistoryRange, now: Date) -> [SpeedTestResult] {
        let since = now.addingTimeInterval(-range.seconds)
        let xs = narrow(results, kind: kind, carrier: carrier).filter { $0.date >= since }
        return xs.sorted { $0.date < $1.date }
    }
}

import CoreGraphics
import Foundation

enum AppStoreLink {
    static let url = "https://apps.apple.com/app/id6761667861"
}

enum PlayStoreLink {
    static let url = "https://play.google.com/store/apps/details?id=com.vialab.speedlab"
}

enum ShareCardFormat: String, CaseIterable, Identifiable {
    case portrait
    case square
    case story

    var id: String { rawValue }

    /// Final rasterized image size in pixels.
    var pixelSize: CGSize {
        switch self {
        case .portrait: return CGSize(width: 1080, height: 1350)
        case .square:   return CGSize(width: 1080, height: 1080)
        case .story:    return CGSize(width: 1080, height: 1920)
        }
    }

    /// SwiftUI layout size in points (rendered at `renderScale`).
    var pointSize: CGSize {
        CGSize(width: pixelSize.width / Self.renderScale,
               height: pixelSize.height / Self.renderScale)
    }

    static let renderScale: CGFloat = 1
}

/// Paylaşım kartı + paylaşım metni için saf biçimleme (birim testli). Kişisel veri (IP, SSID, konum) girmez.
enum ShareCardText {
    /// Bağlantı etiketi: Wi-Fi / 5G / 4G / 3G / Hücresel / Kablolu. Tür bilinmiyorsa nil.
    static func connectionLabel(kind: ConnectionKind?, radioTech: String?, language: AppLanguage) -> String? {
        guard let kind else { return nil }
        switch kind {
        case .wifi:  return "Wi-Fi"
        case .wired: return language == .tr ? "Kablolu" : "Ethernet"
        case .cellular:
            switch radioTech?.uppercased() {
            case "5G", "NR", "NRNSA": return "5G"
            case "LTE", "4G":         return "4G"
            case "3G":                return "3G"
            case "2G", "EDGE":        return "2G"
            default:                  return language == .tr ? "Hücresel" : "Cellular"
            }
        }
    }

    /// "Wi-Fi · Turknet · 13 Ara 2026" — boş/"-" parçalar atlanır.
    static func footer(connection: String?, isp: String, date: String) -> String {
        [connection ?? "", isp, date]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0 != "-" }
            .joined(separator: " · ")
    }

    static func mbps(_ v: Double) -> String { String(format: "%.1f", v) }
    static func ms(_ v: Double) -> String { String(format: "%.0f", v) }

    /// Paylaşım metni: sonuç özeti + iki mağaza bağlantısı.
    static func caption(download: Double, upload: Double, ping: Double, language: AppLanguage) -> String {
        let tr = language == .tr
        let head = tr ? "SpeedLab ile ölçtüm" : "Measured with SpeedLab"
        let cta = tr ? "Sen de ölç:" : "Test yours:"
        return """
        \(head): ↓ \(mbps(download)) Mbps · ↑ \(mbps(upload)) Mbps · \(ms(ping)) ms
        \(cta)
        iPhone: \(AppStoreLink.url)
        Android: \(PlayStoreLink.url)
        """
    }
}

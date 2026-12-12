import SwiftUI

struct ShareCardView: View {
    let result: SpeedTestResult
    let format: ShareCardFormat
    /// "Wi-Fi" / "5G" / "4G"…; nil ise kayıttaki türden türetilir.
    var connectionLabel: String? = nil

    private let loc = LocalizationService.shared

    private var normalized: Double { min(result.downloadSpeed / 200.0, 1.0) }

    private var verdict: (key: String, color: Color) {
        switch result.downloadSpeed {
        case ..<20:    return ("quality_slow", .npOrange)
        case 20..<75:  return ("quality_good", .npCyan)
        default:       return ("quality_excellent", .npGreen)
        }
    }

    private var dateText: String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.locale = Locale(identifier: loc.language == .tr ? "tr_TR" : "en_US")
        return f.string(from: result.date)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Brand
            HStack(spacing: 14) {
                Image("IkonKucuk")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                Text("SpeedLab")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundColor(.white)
            }

            Spacer(minLength: 16)

            ShareGaugeView(value: normalized, speed: result.downloadSpeed, diameter: 420)
                .background(
                    Circle()
                        .fill(RadialGradient(colors: [verdict.color.opacity(0.35), .clear],
                                             center: .center, startRadius: 0, endRadius: 260))
                        .frame(width: 520, height: 520)
                        .blur(radius: 45)
                )

            Text(loc.t(verdict.key))
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(verdict.color)
                .padding(.horizontal, 28)
                .padding(.vertical, 10)
                .background(Capsule().fill(verdict.color.opacity(0.15)))
                .overlay(Capsule().stroke(verdict.color.opacity(0.45), lineWidth: 1.5))
                .padding(.top, 14)

            Spacer(minLength: 16)

            // Secondary metrics
            HStack(spacing: 64) {
                metric(symbol: "arrow.up", value: String(format: "%.1f", result.uploadSpeed), label: loc.t("upload"), color: .npPurple)
                metric(symbol: "dot.radiowaves.left.and.right", value: String(format: "%.0f", result.ping), label: loc.t("ping"), color: .npCyan)
                metric(symbol: "waveform.path", value: String(format: "%.0f", result.jitter), label: loc.t("jitter"), color: .npOrange)
            }

            Spacer(minLength: 20)

            // Footer: bağlantı · ISP · tarih (IP/SSID karta girmez)
            Text(footerText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .font(.system(size: 30, weight: .medium))
                .foregroundColor(.npBrandTextSecondary)

            Spacer(minLength: 36)

            // CTA + QR
            HStack(spacing: 28) {
                if let qr = QRCodeGenerator.generate(from: AppStoreLink.url) {
                    Image(uiImage: qr)
                        .interpolation(.none)
                        .resizable()
                        .frame(width: 150, height: 150)
                        .padding(12)
                        .background(Color.white)
                        .cornerRadius(18)
                }
                Text(loc.t("share_cta"))
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundColor(.npCyan)
            }
        }
        .padding(.vertical, verticalPadding)
        .padding(.horizontal, 80)
        .frame(width: format.pointSize.width, height: format.pointSize.height)
        .background(Color.npBrandBackground)
    }

    private var verticalPadding: CGFloat {
        switch format {
        case .story:    return 140
        case .portrait: return 100
        case .square:   return 80
        }
    }

    private var footerText: String {
        let conn = connectionLabel
            ?? ShareCardText.connectionLabel(kind: result.effectiveKind, radioTech: nil, language: loc.language)
        return ShareCardText.footer(connection: conn, isp: SpeedTestView.shortISP(result.isp), date: dateText)
    }

    private func metric(symbol: String, value: String, label: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .semibold))
                .foregroundColor(color)
            Text(value)
                .font(.system(size: 48, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 26, weight: .medium))
                .foregroundColor(.npBrandTextSecondary)
        }
    }
}

#Preview {
    ShareCardView(
        result: SpeedTestResult(downloadSpeed: 38.2, uploadSpeed: 12.4, ping: 14, jitter: 2, ssid: "Home", isp: "Turknet", ipAddress: "1.2.3.4"),
        format: .square
    )
}

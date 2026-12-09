import SwiftUI

enum AppLinks {
    static let privacyURL = URL(string: "https://bot.tuncabildik.online/privacy/speedlab.html")!
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let writeReviewURL = URL(string: "https://apps.apple.com/app/id6761667861?action=write-review")!
    static let reportAdURL = URL(string: "mailto:info@viagotransfer.com?subject=SpeedLab%20-%20Uygunsuz%20reklam%20bildirimi%20%2F%20Inappropriate%20ad%20report")!
}

struct SettingsView: View {
    @StateObject private var loc = LocalizationService.shared
    @Environment(\.openURL) private var openURL
    @AppStorage(AppearanceSetting.storageKey) private var appearance = AppearanceSetting.system.rawValue

    fileprivate static var appVersion: String {
        let dict = Bundle.main.infoDictionary
        let short = dict?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = dict?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ZStack {
            AuroraBackground()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // Header
                    HStack {
                        Text(loc.t("settings"))
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(.npTextPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                    // Language
                    VStack(spacing: 0) {
                        SettingsSectionHeader(title: loc.t("language"))
                        ForEach(AppLanguage.allCases, id: \.rawValue) { lang in
                            Button {
                                withAnimation { loc.language = lang }
                            } label: {
                                HStack(spacing: 12) {
                                    Text(lang.flag)
                                        .font(.system(size: 22))
                                    Text(lang.displayName)
                                        .font(.system(size: 15, weight: .medium))
                                        .foregroundColor(.npTextPrimary)
                                    Spacer()
                                    if loc.language == lang {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.npCyan)
                                    }
                                }
                                .padding(.horizontal, 16)
                                .padding(.vertical, 12)
                            }
                            if lang != AppLanguage.allCases.last {
                                Divider().background(Color.npBorder).padding(.leading, 54)
                            }
                        }
                    }
                    .glassCard(cornerRadius: 16)
                    .padding(.horizontal, 20)

                    // Appearance
                    VStack(spacing: 0) {
                        SettingsSectionHeader(title: loc.t("appearance"))
                        Picker("", selection: $appearance) {
                            ForEach(AppearanceSetting.allCases, id: \.rawValue) { mode in
                                Text(loc.t(mode.localizationKey)).tag(mode.rawValue)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 14)
                    }
                    .glassCard(cornerRadius: 16)
                    .padding(.horizontal, 20)

                    // General
                    VStack(spacing: 0) {
                        SettingsSectionHeader(title: loc.t("about"))

                        SettingsButton(icon: "star.fill", label: loc.t("rate_app"), color: .npOrange) {
                            openURL(AppLinks.writeReviewURL)
                        }
                        Divider().background(Color.npBorder).padding(.leading, 54)

                        SettingsButton(icon: "exclamationmark.bubble.fill", label: loc.t("report_ad"), color: .npRed) {
                            openURL(AppLinks.reportAdURL)
                        }
                        if AdManager.shared.privacyOptionsRequired {
                            Divider().background(Color.npBorder).padding(.leading, 54)
                            SettingsButton(icon: "hand.raised.fill", label: loc.t("ad_privacy_choices"), color: .npBlue) {
                                Task { await AdManager.shared.presentPrivacyOptions() }
                            }
                        }
                        Divider().background(Color.npBorder).padding(.leading, 54)

                        SettingsButton(icon: "lock.shield.fill", label: loc.t("privacy_policy"), color: .npGreen) {
                            openURL(AppLinks.privacyURL)
                        }
                        Divider().background(Color.npBorder).padding(.leading, 54)

                        SettingsButton(icon: "doc.text.fill", label: loc.t("terms"), color: .npPurple) {
                            openURL(AppLinks.termsURL)
                        }
                    }
                    .glassCard(cornerRadius: 16)
                    .padding(.horizontal, 20)

                    // Footer
                    VStack(spacing: 4) {
                        Text("SpeedLab v\(Self.appVersion)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.npTextSecondary)
                        Text(loc.t("made_by"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.npTextSecondary.opacity(0.6))
                    }
                    .padding(.top, 12)

                    Spacer(minLength: 40)
                }
            }
        }
    }
}

struct SettingsSectionHeader: View {
    let title: String
    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.npTextSecondary)
                .tracking(1)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
}

struct SettingsButton: View {
    let icon: String
    let label: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 14))
                    .foregroundColor(color)
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.npTextPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.npTextSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }
}

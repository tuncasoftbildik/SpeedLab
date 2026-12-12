import XCTest
@testable import SpeedLab

final class ShareCardFormatTests: XCTestCase {
    func test_pixelSizes() {
        XCTAssertEqual(ShareCardFormat.portrait.pixelSize, CGSize(width: 1080, height: 1350))
        XCTAssertEqual(ShareCardFormat.square.pixelSize, CGSize(width: 1080, height: 1080))
        XCTAssertEqual(ShareCardFormat.story.pixelSize, CGSize(width: 1080, height: 1920))
    }
    func test_pointSizeIsPixelOverScale() {
        XCTAssertEqual(ShareCardFormat.square.pointSize.width,
                       1080 / ShareCardFormat.renderScale, accuracy: 0.01)
    }
    func test_appStoreURL() {
        XCTAssertEqual(AppStoreLink.url, "https://apps.apple.com/app/id6761667861")
    }

    func test_playStoreURL() {
        XCTAssertEqual(PlayStoreLink.url, "https://play.google.com/store/apps/details?id=com.vialab.speedlab")
    }

    func test_portraitIsDefaultFirst() {
        XCTAssertEqual(ShareCardFormat.allCases.first, .portrait)
    }

    func test_connectionLabels() {
        XCTAssertEqual(ShareCardText.connectionLabel(kind: .wifi, radioTech: nil, language: .tr), "Wi-Fi")
        XCTAssertEqual(ShareCardText.connectionLabel(kind: .cellular, radioTech: "5G", language: .tr), "5G")
        XCTAssertEqual(ShareCardText.connectionLabel(kind: .cellular, radioTech: "LTE", language: .en), "4G")
        XCTAssertEqual(ShareCardText.connectionLabel(kind: .cellular, radioTech: nil, language: .tr), "Hücresel")
        XCTAssertEqual(ShareCardText.connectionLabel(kind: .cellular, radioTech: nil, language: .en), "Cellular")
        XCTAssertEqual(ShareCardText.connectionLabel(kind: .wired, radioTech: nil, language: .tr), "Kablolu")
        XCTAssertNil(ShareCardText.connectionLabel(kind: nil, radioTech: "5G", language: .tr))
    }

    func test_footerSkipsEmptyParts() {
        XCTAssertEqual(ShareCardText.footer(connection: "5G", isp: "Turkcell", date: "13 Ara 2026"), "5G · Turkcell · 13 Ara 2026")
        XCTAssertEqual(ShareCardText.footer(connection: nil, isp: "-", date: "13 Ara 2026"), "13 Ara 2026")
        XCTAssertEqual(ShareCardText.footer(connection: "Wi-Fi", isp: " ", date: "Dec 13, 2026"), "Wi-Fi · Dec 13, 2026")
    }

    func test_captionTurkishHasBothStoreLinks() {
        let c = ShareCardText.caption(download: 85.54, upload: 20.1, ping: 23.4, language: .tr)
        XCTAssertTrue(c.hasPrefix("SpeedLab ile ölçtüm: ↓ 85.5 Mbps · ↑ 20.1 Mbps · 23 ms"))
        XCTAssertTrue(c.contains("Sen de ölç:"))
        XCTAssertTrue(c.contains("iPhone: https://apps.apple.com/app/id6761667861"))
        XCTAssertTrue(c.contains("Android: https://play.google.com/store/apps/details?id=com.vialab.speedlab"))
    }

    func test_captionEnglish() {
        let c = ShareCardText.caption(download: 0.5, upload: 0.2, ping: 120, language: .en)
        XCTAssertTrue(c.hasPrefix("Measured with SpeedLab: ↓ 0.5 Mbps · ↑ 0.2 Mbps · 120 ms"))
        XCTAssertTrue(c.contains("Test yours:"))
    }

    func testShortISPKnownTurkishOperators() {
        XCTAssertEqual(SpeedTestView.shortISP("Turkcell Iletisim Hizmetleri A.S."), "Turkcell")
        XCTAssertEqual(SpeedTestView.shortISP("Superonline Iletisim Hizmetleri A.S."), "Superonline")
        XCTAssertEqual(SpeedTestView.shortISP("TTNet A.S."), "Türk Telekom")
        XCTAssertEqual(SpeedTestView.shortISP("Turk Telekomunikasyon Anonim Sirketi"), "Türk Telekom")
        XCTAssertEqual(SpeedTestView.shortISP("Vodafone Net Iletisim Hizmetleri"), "Vodafone")
        XCTAssertEqual(SpeedTestView.shortISP("Comcast Cable Inc."), "Comcast Cable")
    }
}

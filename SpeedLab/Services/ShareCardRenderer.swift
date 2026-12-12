import SwiftUI
import UIKit

@MainActor
enum ShareCardRenderer {
    static func render(result: SpeedTestResult, format: ShareCardFormat, connectionLabel: String? = nil) -> UIImage? {
        let view = ShareCardView(result: result, format: format, connectionLabel: connectionLabel)
        let renderer = ImageRenderer(content: view)
        renderer.scale = ShareCardFormat.renderScale
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

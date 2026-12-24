import CoreGraphics
import Foundation
import ScreenCaptureKit
import VocodrCore

enum AnnotationCaptureError: Error {
    case noDisplay
    case noImage
    case renderFailed
    case encodeFailed
}

enum AnnotationCapture {
    static func take(
        display: CGDirectDisplayID, crop: AnnotationCrop, stroke: [CGPoint], number: Int, url: URL
    ) async throws {
        let content = try await SCShareableContent.current
        try Task.checkCancellation()
        guard let screen = content.displays.first(where: { $0.displayID == display }) else {
            throw AnnotationCaptureError.noDisplay
        }
        let process = ProcessInfo.processInfo.processIdentifier
        let excluded = content.applications.filter { $0.processID == process }
        let filter = SCContentFilter(
            display: screen, excludingApplications: excluded, exceptingWindows: [])
        let configuration = SCScreenshotConfiguration()
        configuration.sourceRect = crop.source
        configuration.showsCursor = false
        configuration.width = Int(crop.pixelSize.width)
        configuration.height = Int(crop.pixelSize.height)
        let output = try await SCScreenshotManager.captureScreenshot(
            contentFilter: filter, configuration: configuration)
        try Task.checkCancellation()
        guard let base = output.sdrImage else { throw AnnotationCaptureError.noImage }
        guard let image = AnnotationRenderer.render(base: base, crop: crop, stroke: stroke, number: number)
        else { throw AnnotationCaptureError.renderFailed }
        guard let data = AnnotationRenderer.pngData(for: image) else {
            throw AnnotationCaptureError.encodeFailed
        }
        try AnnotationPhotos.write(data, to: url)
    }
}

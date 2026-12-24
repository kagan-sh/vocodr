import CoreGraphics

public struct AnnotationCrop: Equatable, Sendable {
    public let source: CGRect
    public let pixelSize: CGSize

    public init(source: CGRect, pixelSize: CGSize) {
        self.source = source
        self.pixelSize = pixelSize
    }
}

public enum AnnotationGeometry {
    public static let inkWidth: CGFloat = 8
    public static let padding: CGFloat = 32
    public static let minimumSize = CGSize(width: 240, height: 160)
    public static let maxPixelEdge: CGFloat = 1024

    public static func isClick(_ stroke: [CGPoint]) -> Bool {
        let bounds = strokeBounds(stroke)
        return max(bounds.width, bounds.height) < inkWidth
    }

    public static func strokeBounds(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        var minimumX = first.x
        var maximumX = first.x
        var minimumY = first.y
        var maximumY = first.y
        for point in points.dropFirst() {
            minimumX = min(minimumX, point.x)
            maximumX = max(maximumX, point.x)
            minimumY = min(minimumY, point.y)
            maximumY = max(maximumY, point.y)
        }
        return CGRect(
            x: minimumX, y: minimumY, width: maximumX - minimumX, height: maximumY - minimumY)
    }

    public static func crop(for stroke: [CGPoint], in display: CGRect, scale: CGFloat) -> AnnotationCrop? {
        guard !stroke.isEmpty, display.width > 0, display.height > 0, scale > 0 else { return nil }
        let bounds = strokeBounds(stroke)
        let width = min(max(bounds.width + padding * 2, minimumSize.width), display.width)
        let height = min(max(bounds.height + padding * 2, minimumSize.height), display.height)
        let x = min(max(bounds.midX - width / 2, display.minX), display.maxX - width)
        let y = min(max(bounds.midY - height / 2, display.minY), display.maxY - height)
        let source = CGRect(x: x, y: y, width: width, height: height)
        let rawWidth = source.width * scale
        let rawHeight = source.height * scale
        let factor = min(1, maxPixelEdge / max(rawWidth, rawHeight))
        let pixelSize = CGSize(
            width: max(1, (rawWidth * factor).rounded()),
            height: max(1, (rawHeight * factor).rounded())
        )
        return AnnotationCrop(source: source, pixelSize: pixelSize)
    }
}

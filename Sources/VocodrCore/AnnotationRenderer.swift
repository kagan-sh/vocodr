import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum AnnotationRenderer {
    public static let casingWidth: CGFloat = 8
    public static let inkWidth: CGFloat = 4
    public static let badgeDiameter: CGFloat = 24
    public static let badgeInset: CGFloat = 16
    public static let ringWidth: CGFloat = 2

    private static var cream: CGColor { color(0xEFE9DE) }
    private static var ink: CGColor { color(0x9E421A) }
    private static var navy: CGColor { color(0x141A2C) }

    private static func color(_ hex: UInt32) -> CGColor {
        CGColor(
            srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }

    public static func render(
        base: CGImage, crop: AnnotationCrop, stroke: [CGPoint], number: Int
    ) -> CGImage? {
        guard crop.source.width > 0, crop.source.height > 0, base.width > 0, base.height > 0,
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: base.width, height: base.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let scaleX = CGFloat(base.width) / crop.source.width
        let scaleY = CGFloat(base.height) / crop.source.height
        context.draw(base, in: CGRect(x: 0, y: 0, width: base.width, height: base.height))
        let mapped = stroke.map { point in
            CGPoint(
                x: (point.x - crop.source.minX) * scaleX,
                y: CGFloat(base.height) - (point.y - crop.source.minY) * scaleY)
        }
        draw(stroke: mapped, in: context, scale: (scaleX + scaleY) / 2)
        drawBadge(number: number, in: context, width: base.width, height: base.height, scale: scaleX)
        return context.makeImage()
    }

    private static func draw(stroke: [CGPoint], in context: CGContext, scale: CGFloat) {
        guard let first = stroke.first else { return }
        context.setLineCap(.round)
        context.setLineJoin(.round)
        let path = CGMutablePath()
        if stroke.count == 1 {
            context.setFillColor(cream)
            context.fillEllipse(
                in: CGRect(
                    x: first.x - casingWidth * scale / 2, y: first.y - casingWidth * scale / 2,
                    width: casingWidth * scale, height: casingWidth * scale))
            context.setFillColor(ink)
            context.fillEllipse(
                in: CGRect(
                    x: first.x - inkWidth * scale / 2, y: first.y - inkWidth * scale / 2,
                    width: inkWidth * scale, height: inkWidth * scale))
            return
        }
        path.move(to: first)
        for point in stroke.dropFirst() { path.addLine(to: point) }
        context.addPath(path)
        context.setStrokeColor(cream)
        context.setLineWidth(casingWidth * scale)
        context.strokePath()
        context.addPath(path)
        context.setStrokeColor(ink)
        context.setLineWidth(inkWidth * scale)
        context.strokePath()
    }

    private static func drawBadge(number: Int, in context: CGContext, width: Int, height: Int, scale: CGFloat) {
        let radius = badgeDiameter * scale / 2
        let center = CGPoint(
            x: badgeInset * scale, y: CGFloat(height) - badgeInset * scale)
        let circle = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.setFillColor(navy)
        context.fillEllipse(in: circle)
        context.setStrokeColor(cream)
        context.setLineWidth(ringWidth * scale)
        context.strokeEllipse(in: circle)
        drawDigit(number, centeredAt: center, in: context, scale: scale)
    }

    private static func drawDigit(_ number: Int, centeredAt center: CGPoint, in context: CGContext, scale: CGFloat) {
        let digits = String(number)
        let points: CGFloat = digits.count <= 1 ? 12 : digits.count == 2 ? 10 : 8
        let font =
            CTFontCreateUIFontForLanguage(.emphasizedSystem, points * scale, nil)
            ?? CTFontCreateWithName("Helvetica-Bold" as CFString, points * scale, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): cream,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: digits, attributes: attributes))
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
        context.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY)
        CTLineDraw(line, context)
    }

    public static func pngData(for image: CGImage) -> Data? {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data, UTType.png.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

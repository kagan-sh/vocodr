import AppKit
import VocodrCore

enum SquareInk {
    static let size = CGSize(width: 124, height: 120)
    static let cells = 4

    private static let ink = color(0x0D111C)
    private static let paper = color(0xEFE9DE)
    private static let glass = color(0x0C101B)

    static func color(_ hex: UInt32, alpha: Double = 1) -> CGColor {
        CGColor(
            srgbRed: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: alpha)
    }

    static func enamel(scale: Double, color squareColor: SquareColor) -> CGImage? {
        let tones = squareColor.tones
        return image(cells: cells, scale: scale) { context, cell in
            let shape = Outline(radius: CGSize(width: 46, height: 44), exponent: 4.6, seed: 24, cell: cell)
            context.addPath(shape.outer)
            context.setStrokeColor(paper)
            context.setLineWidth(4.5)
            context.strokePath()
            shape.fill(color(tones.base.rgb), ink: ink, in: context) {
                context.saveGState()
                context.translateBy(x: -20, y: -34)
                context.rotate(by: -0.4)
                context.setFillColor(color(tones.highlight.rgb))
                context.fillEllipse(in: CGRect(x: -44, y: -24, width: 88, height: 48))
                context.restoreGState()
                engrave(context, cell: cell, tone: tones.engrave)
            }
        }
    }

    static func dial(scale: Double, tick: Double) -> CGImage? {
        image(cells: 1, scale: scale) { context, _ in
            context.addPath(ticks(0..<11))
            stroke(context, color: ink, width: tick)
            Outline(radius: CGSize(width: 30.5, height: 30.5), exponent: 2, seed: 42, cell: 0)
                .fill(glass, ink: ink, in: context) {
                    context.addLines(between: [CGPoint(x: -23, y: -9), CGPoint(x: -17, y: -18)])
                    stroke(context, color: color(0xEFE9DE, alpha: 0.27), width: 2)
                }
        }
    }

    static func scanLines(scale: Double) -> CGImage? {
        image(cells: 1, scale: scale) { context, _ in
            context.addEllipse(in: CGRect(x: -28, y: -28, width: 56, height: 56))
            context.clip()
            context.setFillColor(color(0x0C101B, alpha: 0.3))
            for y in stride(from: -27.0, to: 28, by: 3) {
                context.fill(CGRect(x: -30, y: y, width: 60, height: 0.9))
            }
        }
    }

    static func ticks(_ range: Range<Int>) -> CGPath {
        let path = CGMutablePath()
        for index in range {
            let angle = Double(-135 + 27 * index) * .pi / 180
            path.move(to: CGPoint(x: sin(angle) * 34.5, y: -cos(angle) * 34.5))
            path.addLine(to: CGPoint(x: sin(angle) * 39.5, y: -cos(angle) * 39.5))
        }
        return path
    }

    private static func stroke(_ context: CGContext, color: CGColor, width: Double) {
        context.setStrokeColor(color)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.strokePath()
    }

    private static func engrave(_ context: CGContext, cell: Int, tone: HexColor) {
        for index in 0..<4 {
            let step = Double(index)
            let scale = 0.93 - step * 0.085
            let path = CGMutablePath()
            path.addArc(
                center: .zero, radius: 1, startAngle: -0.25 + step * 0.13, endAngle: 1.75 - step * 0.17,
                clockwise: false, transform: CGAffineTransform(scaleX: 50 * scale, y: 49 * scale))
            context.addPath(path)
            context.setLineDash(
                phase: noise(55 + index * 3 + cell * 17) * 2,
                lengths: [9 + noise(55 + index) * 4, 2.2, 15 + noise(64 + index) * 6, 3, 5, 2.5])
            stroke(context, color: color(tone.rgb), width: 1.5 - step * 0.16)
        }
        context.setLineDash(phase: 0, lengths: [])
    }

    private static func image(cells: Int, scale: Double, draw: (CGContext, Int) -> Void) -> CGImage? {
        let width = Int((size.width * scale).rounded(.up))
        let height = Int((size.height * scale).rounded(.up))
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width * cells, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        for cell in 0..<cells {
            context.saveGState()
            context.translateBy(x: (Double(cell) + 0.5) * Double(width), y: Double(height) / 2)
            context.scaleBy(x: scale, y: -scale)
            draw(context, cell)
            context.restoreGState()
        }
        return context.makeImage()
    }

    private static func noise(_ index: Int) -> Double {
        let value = sin(Double(index) * 127.1 + 311.7) * 43_758.5453
        return (value - value.rounded(.down)) * 2 - 1
    }

    private struct Outline {
        let outer: CGPath
        private let inner: CGPath

        init(radius: CGSize, exponent: Double, seed: Int, cell: Int) {
            let count = 34
            let points = (0..<count).map { index in
                let angle = Double(index) / Double(count) * 2 * .pi
                let x = copysign(pow(abs(cos(angle)), 2 / exponent), cos(angle))
                let y = copysign(pow(abs(sin(angle)), 2 / exponent), sin(angle))
                return CGPoint(x: radius.width * x, y: radius.height * y)
            }
            let width = 3.1
            var outer: [CGPoint] = []
            var inner: [CGPoint] = []
            for (index, point) in points.enumerated() {
                let before = points[(index + count - 1) % count]
                let after = points[(index + 1) % count]
                let length = max(hypot(after.x - before.x, after.y - before.y), 0.001)
                let normal = CGPoint(x: (after.y - before.y) / length, y: (before.x - after.x) / length)
                let wobble = noise(seed + index * 7 + cell * 131) * 0.42
                let shade = max(0, normal.x * 0.55 + normal.y * 0.8)
                let weight = width * (0.55 + 0.55 * shade) + abs(noise(seed + index * 13 + cell * 57)) * 0.5
                let out = wobble + width * 0.45
                outer.append(CGPoint(x: point.x + normal.x * out, y: point.y + normal.y * out))
                inner.append(
                    CGPoint(x: point.x - normal.x * (weight - wobble), y: point.y - normal.y * (weight - wobble)))
            }
            self.outer = Self.smooth(outer)
            self.inner = Self.smooth(inner)
        }

        func fill(_ fill: CGColor, ink: CGColor, in context: CGContext, details: () -> Void) {
            context.addPath(outer)
            context.setFillColor(fill)
            context.fillPath()
            context.saveGState()
            context.addPath(outer)
            context.clip()
            details()
            context.restoreGState()
            context.addPath(outer)
            context.addPath(inner)
            context.setFillColor(ink)
            context.fillPath(using: .evenOdd)
        }

        private static func smooth(_ points: [CGPoint]) -> CGPath {
            let path = CGMutablePath()
            func middle(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
            path.move(to: middle(points[points.count - 1], points[0]))
            for (index, point) in points.enumerated() {
                path.addQuadCurve(to: middle(point, points[(index + 1) % points.count]), control: point)
            }
            path.closeSubpath()
            return path
        }
    }
}

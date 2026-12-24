import CoreGraphics
import Foundation

public enum SquarePerch {
    static let gap = 12.0
    static let tallest = 160.0

    public static func likelyField(in window: CGRect) -> CGRect {
        CGRect(
            x: window.midX - window.width / 4, y: window.minY + 24, width: window.width / 2,
            height: min(80, window.height / 4))
    }

    public static func origin(
        beside field: CGRect, caret: CGRect?, in visibleFrame: CGRect, size: CGSize
    ) -> CGPoint? {
        let scale = max(Double(size.height) / Double(SquareSize.regularBody.height), 0.1)
        let gap = gap * scale
        let isTall = field.height > tallest
        let line = isTall ? caret ?? likelyField(in: field) : field
        let level = line.midY - size.height / 2
        let inside = field.maxX - size.width - gap
        let places = [
            CGPoint(x: field.maxX + gap, y: level), CGPoint(x: field.minX - size.width - gap, y: level),
            CGPoint(x: inside, y: isTall ? level : field.maxY + gap), CGPoint(x: inside, y: line.maxY + gap),
            CGPoint(x: inside, y: line.minY - size.height - gap),
        ]
        return places.lazy
            .map { PillPosition.clampedOrigin($0, in: visibleFrame, pillSize: size) }
            .first { !CGRect(origin: $0, size: size).intersects(line.insetBy(dx: -gap / 2, dy: -gap / 2)) }
    }

    public static func corner(awayFrom field: CGRect, in visibleFrame: CGRect, size: CGSize) -> PillPosition {
        let scale = max(Double(size.height) / Double(SquareSize.regularBody.height), 0.1)
        let corners = [PillPosition.corner, .init(x: 1, y: 1), .init(x: 0, y: 0), .init(x: 0, y: 1)]
        return corners.first { corner in
            let origin = corner.origin(in: visibleFrame, pillSize: size)
            return !CGRect(origin: origin, size: size).insetBy(dx: -tallest * scale, dy: -tallest * scale)
                .intersects(field)
        } ?? .corner
    }

    public static func exit(from square: CGRect, screen: CGRect, others: [CGRect]) -> CGPoint {
        let past = 24 * max(Double(square.height) / Double(SquareSize.regularBody.height), 0.1)
        let exits = [
            CGPoint(x: screen.maxX + past, y: square.minY),
            CGPoint(x: square.minX, y: screen.minY - square.height - past),
            CGPoint(x: screen.minX - square.width - past, y: square.minY),
            CGPoint(x: square.minX, y: screen.maxY + past),
        ]
        let free = exits.filter { exit in
            !others.contains { $0.intersects(CGRect(origin: exit, size: square.size)) }
        }
        let distance = { (exit: CGPoint) in hypot(exit.x - square.minX, exit.y - square.minY) }
        return (free.isEmpty ? exits : free).min { distance($0) < distance($1) } ?? square.origin
    }

    public static func duration(over distance: Double) -> Double {
        min(0.35 + distance / 2200, 0.95)
    }
}

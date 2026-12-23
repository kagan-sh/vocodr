import CoreGraphics
import Foundation

public struct PillPosition: Codable, Equatable, Sendable {
    public static let defaultMargin: Double = 24
    public static let defaultSnapThreshold: Double = 16
    public static let corner = PillPosition(x: 1, y: 0)

    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = Self.unit(x)
        self.y = Self.unit(y)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.x = Self.unit(try container.decode(Double.self, forKey: .x))
        self.y = Self.unit(try container.decode(Double.self, forKey: .y))
    }

    public static func defaultOrigin(
        in visibleFrame: CGRect,
        pillSize: CGSize,
        margin: Double = defaultMargin
    ) -> CGPoint {
        let inset = max(0, margin)
        let minY = Double(visibleFrame.minY)
        let maxY = max(minY, Double(visibleFrame.maxY - pillSize.height))
        let y = min(minY + inset, maxY)
        return CGPoint(x: Double(visibleFrame.midX - pillSize.width / 2), y: y)
    }

    public static func clampedOrigin(
        _ origin: CGPoint,
        in visibleFrame: CGRect,
        pillSize: CGSize,
        margin: Double = defaultMargin
    ) -> CGPoint {
        let bounds = usableBounds(in: visibleFrame, pillSize: pillSize, margin: margin)
        let x = bounds.spanX > 0 ? min(max(Double(origin.x), bounds.minX), bounds.maxX) : bounds.minX
        let y = bounds.spanY > 0 ? min(max(Double(origin.y), bounds.minY), bounds.maxY) : bounds.minY
        return CGPoint(x: x, y: y)
    }

    public func origin(
        in visibleFrame: CGRect,
        pillSize: CGSize,
        margin: Double = defaultMargin
    ) -> CGPoint {
        let bounds = Self.usableBounds(in: visibleFrame, pillSize: pillSize, margin: margin)
        let x = bounds.minX + Self.unit(self.x) * bounds.spanX
        let y = bounds.minY + Self.unit(self.y) * bounds.spanY
        return CGPoint(x: x, y: y)
    }

    public static func resolvedOrigin(
        for position: PillPosition?,
        in visibleFrame: CGRect,
        pillSize: CGSize,
        margin: Double = defaultMargin
    ) -> CGPoint {
        if let position {
            return position.origin(in: visibleFrame, pillSize: pillSize, margin: margin)
        }
        return defaultOrigin(in: visibleFrame, pillSize: pillSize, margin: margin)
    }

    public static func pillOrigin(
        forPanelOrigin origin: CGPoint,
        panelSize: CGSize,
        pillSize: CGSize,
        bottomInset: Double
    ) -> CGPoint {
        let offset = pillOffset(panelSize: panelSize, pillSize: pillSize, bottomInset: bottomInset)
        return CGPoint(x: Double(origin.x) + Double(offset.x), y: Double(origin.y) + Double(offset.y))
    }

    public static func panelOrigin(
        forPillOrigin origin: CGPoint,
        panelSize: CGSize,
        pillSize: CGSize,
        bottomInset: Double
    ) -> CGPoint {
        let offset = pillOffset(panelSize: panelSize, pillSize: pillSize, bottomInset: bottomInset)
        return CGPoint(x: Double(origin.x) - Double(offset.x), y: Double(origin.y) - Double(offset.y))
    }

    public static func clampedPanelOrigin(
        _ origin: CGPoint,
        in visibleFrame: CGRect,
        panelSize: CGSize,
        pillSize: CGSize,
        bottomInset: Double,
        margin: Double = defaultMargin
    ) -> CGPoint {
        let pill = pillOrigin(
            forPanelOrigin: origin, panelSize: panelSize, pillSize: pillSize, bottomInset: bottomInset)
        let clamped = clampedOrigin(pill, in: visibleFrame, pillSize: pillSize, margin: margin)
        return panelOrigin(
            forPillOrigin: clamped, panelSize: panelSize, pillSize: pillSize, bottomInset: bottomInset)
    }

    public static func resolvedPanelOrigin(
        for position: PillPosition?,
        in visibleFrame: CGRect,
        panelSize: CGSize,
        pillSize: CGSize,
        bottomInset: Double,
        margin: Double = defaultMargin
    ) -> CGPoint {
        let pill = resolvedOrigin(for: position, in: visibleFrame, pillSize: pillSize, margin: margin)
        return panelOrigin(forPillOrigin: pill, panelSize: panelSize, pillSize: pillSize, bottomInset: bottomInset)
    }

    public static func from(
        panelOrigin: CGPoint,
        in visibleFrame: CGRect,
        panelSize: CGSize,
        pillSize: CGSize,
        bottomInset: Double,
        margin: Double = defaultMargin,
        snapThreshold: Double = defaultSnapThreshold,
        home: PillPosition? = nil
    ) -> PillPosition? {
        let pill = pillOrigin(
            forPanelOrigin: panelOrigin, panelSize: panelSize, pillSize: pillSize, bottomInset: bottomInset)
        return from(
            origin: pill, in: visibleFrame, pillSize: pillSize, margin: margin, snapThreshold: snapThreshold,
            home: home)
    }

    public static func from(
        origin: CGPoint,
        in visibleFrame: CGRect,
        pillSize: CGSize,
        margin: Double = defaultMargin,
        snapThreshold: Double = defaultSnapThreshold,
        home: PillPosition? = nil
    ) -> PillPosition? {
        let clamped = clampedOrigin(origin, in: visibleFrame, pillSize: pillSize, margin: margin)
        let center = resolvedOrigin(for: home, in: visibleFrame, pillSize: pillSize, margin: margin)
        if hypot(Double(clamped.x - center.x), Double(clamped.y - center.y)) <= max(0, snapThreshold) {
            return nil
        }
        let bounds = usableBounds(in: visibleFrame, pillSize: pillSize, margin: margin)
        let nx = bounds.spanX > 0 ? (Double(clamped.x) - bounds.minX) / bounds.spanX : 0.5
        let ny = bounds.spanY > 0 ? (Double(clamped.y) - bounds.minY) / bounds.spanY : 0.0
        return PillPosition(x: nx, y: ny)
    }

    public static func origin(
        beside square: CGRect, in visibleFrame: CGRect, pillSize: CGSize, gap: Double = 8
    ) -> CGPoint {
        let isRight = square.midX < visibleFrame.midX
        let x = isRight ? Double(square.maxX) + gap : Double(square.minX - pillSize.width) - gap
        let level = clampedOrigin(
            CGPoint(x: x, y: Double(square.midY - pillSize.height / 2)), in: visibleFrame, pillSize: pillSize)
        guard CGRect(origin: level, size: pillSize).intersects(square) else { return level }
        let isAbove = square.midY < visibleFrame.midY
        let y = isAbove ? Double(square.maxY) + gap : Double(square.minY - pillSize.height) - gap
        return clampedOrigin(CGPoint(x: x, y: y), in: visibleFrame, pillSize: pillSize)
    }

    public static func screenIndex(holding pill: CGRect, among screens: [CGRect]) -> Int? {
        let center = CGPoint(x: pill.midX, y: pill.midY)
        return screens.firstIndex { $0.contains(center) } ?? screens.firstIndex { $0.intersects(pill) }
    }

    private struct Bounds {
        let minX: Double
        let maxX: Double
        let minY: Double
        let maxY: Double

        var spanX: Double { maxX - minX }
        var spanY: Double { maxY - minY }
    }

    private static func usableBounds(in visibleFrame: CGRect, pillSize: CGSize, margin: Double) -> Bounds {
        let inset = max(0, margin)
        let spanX = Double(visibleFrame.width - pillSize.width) - 2 * inset
        let minX: Double
        let maxX: Double
        if spanX > 0 {
            minX = Double(visibleFrame.minX) + inset
            maxX = minX + spanX
        } else {
            minX = Double(visibleFrame.midX - pillSize.width / 2)
            maxX = minX
        }
        let spanY = Double(visibleFrame.height - pillSize.height) - 2 * inset
        let minY: Double
        let maxY: Double
        if spanY > 0 {
            minY = Double(visibleFrame.minY) + inset
            maxY = minY + spanY
        } else {
            let floorY = Double(visibleFrame.minY)
            let ceilingY = max(floorY, Double(visibleFrame.maxY - pillSize.height))
            minY = min(floorY + inset, ceilingY)
            maxY = minY
        }
        return Bounds(minX: minX, maxX: maxX, minY: minY, maxY: maxY)
    }

    private static func pillOffset(panelSize: CGSize, pillSize: CGSize, bottomInset: Double) -> CGPoint {
        CGPoint(x: Double(panelSize.width - pillSize.width) / 2, y: bottomInset)
    }

    private static func unit(_ value: Double) -> Double {
        guard value.isFinite else { return 0.5 }
        return min(max(value, 0), 1)
    }
}

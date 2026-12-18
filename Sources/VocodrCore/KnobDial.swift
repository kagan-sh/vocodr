import CoreGraphics

/// The detents of a knob that turns through 270 degrees: the first choice points at -135 degrees, the
/// last at +135, the rest evenly between. Angles are degrees clockwise from straight up.
public struct KnobDial: Equatable, Sendable {
    public static let sweep = 270.0
    /// How far a vertical drag goes for one detent.
    public static let pointsPerStep = 24.0
    /// A drag shorter than this is a click.
    public static let clickDistance = 3.0

    public let count: Int

    public init(count: Int) {
        self.count = max(count, 0)
    }

    public func angle(of index: Int) -> Double {
        guard count > 1 else { return 0 }
        return -Self.sweep / 2 + Self.sweep * Double(clamped(index)) / Double(count - 1)
    }

    public var tickAngles: [Double] {
        (0..<count).map(angle(of:))
    }

    public func clamped(_ index: Int) -> Int {
        min(max(index, 0), max(count - 1, 0))
    }

    public func stepped(_ index: Int, by steps: Int) -> Int {
        clamped(index + steps)
    }

    /// A click goes to the next choice, and from the last back to the first.
    public func clicked(_ index: Int) -> Int {
        count == 0 ? 0 : (clamped(index) + 1) % count
    }

    /// The detent nearest an angle; the gap at the bottom goes to the nearer end.
    public func nearest(toAngle angle: Double) -> Int {
        guard count > 1 else { return 0 }
        let turned = min(max(angle, -Self.sweep / 2), Self.sweep / 2) + Self.sweep / 2
        return clamped(Int((turned / Self.sweep * Double(count - 1)).rounded()))
    }

    /// Where a drag leaves the knob. A drag that starts on the ring, outside the cap, points the knob at
    /// the pointer; one that starts on the cap turns it by its height, up to the right.
    public func dragged(_ drag: KnobDrag) -> Int {
        let distance = hypot(drag.location.x - drag.start.x, drag.location.y - drag.start.y)
        if distance < Self.clickDistance { return clicked(drag.index) }
        let fromCenter = hypot(drag.start.x - drag.center.x, drag.start.y - drag.center.y)
        if fromCenter > drag.capRadius {
            return nearest(toAngle: Self.angle(of: drag.location, around: drag.center))
        }
        return stepped(drag.index, by: Int((-(drag.location.y - drag.start.y) / Self.pointsPerStep).rounded()))
    }

    /// In view coordinates, where y grows down.
    public static func angle(of point: CGPoint, around center: CGPoint) -> Double {
        atan2(point.x - center.x, center.y - point.y) * 180 / .pi
    }
}

/// A drag on a knob, in view coordinates.
public struct KnobDrag: Sendable {
    public let index: Int
    public let start: CGPoint
    public let location: CGPoint
    public let center: CGPoint
    public let capRadius: Double

    public init(index: Int, start: CGPoint, location: CGPoint, center: CGPoint, capRadius: Double) {
        self.index = index
        self.start = start
        self.location = location
        self.center = center
        self.capRadius = capRadius
    }
}

/// Turns scroll wheel and trackpad deltas into detents. A wheel click is one detent; a trackpad's
/// fine deltas add up until they make one.
public struct KnobScroll: Sendable {
    public static let pointsPerStep = 16.0
    private var pending = 0.0

    public init() {}

    /// A positive delta (scrolling up) turns right.
    public mutating func steps(for delta: Double, precise: Bool) -> Int {
        guard precise else { return delta > 0 ? 1 : delta < 0 ? -1 : 0 }
        pending += delta
        let steps = Int(pending / Self.pointsPerStep)
        pending -= Double(steps) * Self.pointsPerStep
        return steps
    }
}

/// The menu bar knob while Vocodr listens or speaks: its ticks light in turn, back and forth, and the
/// pointer follows the lit one.
public enum KnobSweep {
    public static let angles = KnobDial(count: 7).tickAngles

    /// Which angle shows at a tick of the clock: up the list, then back down.
    public static func frame(at tick: Int, count: Int = angles.count) -> Int {
        guard count > 1 else { return 0 }
        let period = 2 * (count - 1)
        let phase = ((tick % period) + period) % period
        return phase < count ? phase : period - phase
    }
}

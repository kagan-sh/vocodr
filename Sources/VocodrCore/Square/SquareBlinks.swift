import Foundation

public struct SquareBlink: Equatable, Sendable {
    public struct Dip: Equatable, Sendable {
        public let at: Double
        public let close: Double
        public let hold: Double
        public let open: Double
        public var duration: Double { close + hold + open }
    }

    public let at: Double
    public let dips: [Dip]
    public let gazeShift: Double?
    public var duration: Double { dips.reduce(0) { max($0, $1.at + $1.duration) } }
}

public struct SquareBlinkPlan: Equatable, Sendable {
    public let duration: Double
    public let blinks: [SquareBlink]
    public let values: [Double]
    public let keyTimes: [Double]

    init(duration: Double, blinks: [SquareBlink], depth: Double = 0.08) {
        self.duration = duration
        self.blinks = blinks
        guard duration > 0 else {
            values = [1]
            keyTimes = [0]
            return
        }
        var points: [(Double, Double)] = [(0, 1)]
        for blink in blinks {
            for dip in blink.dips {
                let start = blink.at + dip.at
                guard start + dip.duration <= duration else { continue }
                points.append((start, 1))
                points.append((start + dip.close, depth))
                points.append((start + dip.close + dip.hold, depth))
                points.append((start + dip.duration, 1))
            }
        }
        var unique = points.sorted { $0.0 < $1.0 }.reduce(into: [(Double, Double)]()) { result, point in
            if let last = result.last, abs(last.0 - point.0) < 0.0001 {
                result[result.count - 1] = (last.0, point.1)
            } else {
                result.append(point)
            }
        }
        if let last = unique.last, last.0 < duration - 0.0001 { unique.append((duration, 1)) }
        values = unique.map(\.1)
        keyTimes = unique.map { min(max($0.0 / duration, 0), 1) }
    }
}

public struct SquareBlinks: Sendable {
    private var due: Double?

    public init() {}

    public mutating func plan(
        from now: Double, through end: Double, sleepy: Bool, dozing: Bool = false,
        using generator: inout some RandomNumberGenerator
    ) -> SquareBlinkPlan {
        let length = max(0, end - now)
        var start = due.map { max($0, now) } ?? now + Self.gap(sleepy: sleepy, dozing: dozing, using: &generator)
        var blinks: [SquareBlink] = []
        while start < end, blinks.count < 64 {
            let double = !dozing && Double.random(in: 0..<1, using: &generator) < (sleepy ? 0.06 : 0.2)
            let glance =
                !dozing && Double.random(in: 0..<1, using: &generator) < 0.16
                ? (Double.random(in: 0..<1, using: &generator) < 0.5 ? -1.0 : 1.0) : nil
            let blink = Self.blink(
                at: start - now, sleepy: sleepy || dozing, double: double, glance: glance, using: &generator)
            guard start - now + blink.duration <= length else { break }
            blinks.append(blink)
            start += Self.gap(sleepy: sleepy, dozing: dozing, using: &generator)
        }
        due = start
        return SquareBlinkPlan(duration: length, blinks: blinks, depth: dozing ? 0.5 : 0.08)
    }

    public static func brief(using generator: inout some RandomNumberGenerator) -> SquareBlinkPlan {
        let glance: Double? =
            Double.random(in: 0..<1, using: &generator) < 0.35
            ? (Bool.random(using: &generator) ? 1.0 : -1.0) : nil
        let blink = Self.blink(at: 0.12, sleepy: false, double: false, glance: glance, using: &generator)
        return SquareBlinkPlan(duration: 1.5, blinks: [blink])
    }

    private static func gap(
        sleepy: Bool, dozing: Bool, using generator: inout some RandomNumberGenerator
    ) -> Double {
        dozing
            ? Double.random(in: 9...22, using: &generator)
            : Double.random(in: sleepy ? 2.6...7 : 2...7, using: &generator)
    }

    private static func blink(
        at time: Double, sleepy: Bool, double: Bool, glance: Double?,
        using generator: inout some RandomNumberGenerator
    ) -> SquareBlink {
        let first = Self.dip(sleepy: sleepy, short: false, using: &generator)
        var dips = [first]
        if double {
            let second = Self.dip(sleepy: sleepy, short: true, using: &generator)
            dips.append(
                SquareBlink.Dip(at: first.duration + 0.22, close: second.close, hold: second.hold, open: second.open))
        }
        return SquareBlink(at: time, dips: dips, gazeShift: glance)
    }

    private static func dip(
        sleepy: Bool, short: Bool, using generator: inout some RandomNumberGenerator
    ) -> SquareBlink.Dip {
        let factor = short ? 0.78 : 1
        return SquareBlink.Dip(
            at: 0,
            close: ((sleepy ? 0.16 : 0.06) + Double.random(in: 0...0.015, using: &generator)) * factor,
            hold: ((sleepy ? 0.1 : 0.02) + Double.random(in: 0...0.02, using: &generator)) * factor,
            open: ((sleepy ? 0.3 : 0.11) + Double.random(in: 0...0.03, using: &generator)) * factor)
    }
}

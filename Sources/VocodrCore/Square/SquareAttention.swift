import CoreGraphics
import Foundation

public struct SquareLookTarget: Equatable, Sendable {
    public let turn: Double
    public let nod: Double
    public static let forward = SquareLookTarget(turn: 0, nod: 0)

    public init(turn: Double, nod: Double) {
        self.turn = min(max(turn, -1), 1)
        self.nod = min(max(nod, -1), 1)
    }
}

public enum SquareLookMode: Equatable, Sendable {
    case resting, dictating, speaking, thinking, dozing
}

public struct SquareLooks: Sendable {
    private var nextAt = -Double.infinity

    public init() {}

    public mutating func pick(
        mode: SquareLookMode, square: CGRect, field: CGRect?, pointer: CGPoint?, now: Double,
        using generator: inout some RandomNumberGenerator
    ) -> SquareLookTarget? {
        guard now >= nextAt else { return nil }
        guard
            let target = SquareGaze.pick(mode: mode, square: square, field: field, pointer: pointer, using: &generator)
        else { return nil }
        nextAt = now + Double.random(in: 18...34, using: &generator)
        return target
    }
}

public enum SquareGaze {
    public static func target(from square: CGRect, toward point: CGPoint) -> SquareLookTarget {
        let width = Double(square.width) / Double(SquareSize.regularBody.width)
        let dx = (point.x - square.midX) / (220 * width)
        let dy = -(point.y - square.midY) / (160 * width)
        let length = hypot(dx, dy)
        let scale = length > 1 ? 1 / length : 1
        return SquareLookTarget(turn: dx * scale * 0.85, nod: dy * scale * 0.55)
    }

    public static func pick(
        mode: SquareLookMode, square: CGRect, field: CGRect?, pointer: CGPoint?,
        using generator: inout some RandomNumberGenerator
    ) -> SquareLookTarget? {
        guard mode != .dozing, mode != .thinking else { return nil }
        let width = Double(square.width) / Double(SquareSize.regularBody.width)
        if let pointer, hypot(pointer.x - square.midX, pointer.y - square.midY) <= 170 * width {
            if mode == .resting || Double.random(in: 0..<1, using: &generator) < 0.6 {
                return target(from: square, toward: pointer)
            }
        }
        guard let field, square.insetBy(dx: -48 * width, dy: -48 * width).intersects(field),
            mode == .resting || (mode == .dictating && Double.random(in: 0..<1, using: &generator) < 0.4)
        else { return nil }
        return target(from: square, toward: CGPoint(x: field.midX, y: field.midY))
    }

    public static func idleMotion(
        from start: SquarePose, to target: SquareLookTarget, duration: Double,
        shifts: [(at: Double, side: Double)] = [], dozing: Bool = false,
        using generator: inout some RandomNumberGenerator
    ) -> SquareMotion? {
        guard !dozing else { return nil }
        var transitions: [(time: Double, target: SquareLookTarget)] = []
        if target != .forward {
            let held = min(Double.random(in: 1...3, using: &generator), max(0.2, duration - 0.6))
            transitions += [(0, target), (held, .forward)]
        } else {
            transitions.append((0, .forward))
            for shift in shifts.prefix(4).sorted(by: { $0.at < $1.at })
            where shift.at > 0.1 && shift.at < duration - 0.4 {
                let side = SquareLookTarget(turn: shift.side < 0 ? -0.72 : 0.72, nod: 0)
                let back = min(shift.at + Double.random(in: 0.5...1.6, using: &generator), duration - 0.2)
                transitions += [(shift.at, side), (back, .forward)]
            }
        }
        var micro: (at: Double, x: Double, y: Double)?
        if duration >= 2.2, Double.random(in: 0..<1, using: &generator) < 0.28 {
            let at = Double.random(in: 0.8...(duration - 0.4), using: &generator)
            micro = (
                at,
                Double.random(in: 0.02...0.045, using: &generator) * (Bool.random(using: &generator) ? 1 : -1),
                Double.random(in: 0.015...0.03, using: &generator) * (Bool.random(using: &generator) ? 1 : -1)
            )
        }
        let startMoment = SquareMotion.Moment(pose: start, velocity: SIMD16())
        return SquareMotion(sampledFrom: startMoment, duration: duration) { time in
            pose(from: start, transitions: transitions, micro: micro, at: time)
        }
    }

    static func transition(from start: SquarePose, target: SquareLookTarget, elapsed: Double) -> SquarePose {
        var pose = start
        let eye = easeOut(min(max(elapsed, 0) / 0.06, 1))
        let head = ease(min(max((elapsed - 0.1) / 0.22, 0), 1))
        let body = ease(min(max((elapsed - 0.18) / 0.28, 0), 1))
        pose[.gazeX] = start[.gazeX] + (target.turn - start[.gazeX]) * eye
        pose[.gazeY] = start[.gazeY] + (target.nod - start[.gazeY]) * eye
        pose[.turn] = start[.turn] + (target.turn - start[.turn]) * head
        pose[.nod] = start[.nod] + (target.nod - start[.nod]) * head
        pose[.lean] = start[.lean] + (target.turn * 0.12 - start[.lean]) * body
        return pose
    }

    static func pose(
        from start: SquarePose, transitions: [(time: Double, target: SquareLookTarget)],
        micro: (at: Double, x: Double, y: Double)?, at time: Double
    ) -> SquarePose {
        guard let first = transitions.first, time >= first.time else { return start }
        var index = transitions.count - 1
        while index > 0, transitions[index].time > time { index -= 1 }
        let from = index == 0 ? start : transition(from: start, target: transitions[index - 1].target, elapsed: 1)
        var current = transition(
            from: from, target: transitions[index].target, elapsed: time - transitions[index].time)
        if let micro, time >= micro.at {
            let drift = easeOut(min(max((time - micro.at) / 0.06, 0), 1))
            current[.gazeX] += micro.x * drift
            current[.gazeY] += micro.y * drift
        }
        return current
    }

    private static func ease(_ part: Double) -> Double {
        part * part * part * (part * (6 * part - 15) + 10)
    }

    private static func easeOut(_ part: Double) -> Double {
        1 - pow(1 - part, 2)
    }
}

import Foundation

public enum SquareMood: String, CaseIterable, Sendable {
    case lively, calm
}

public enum SquareTrick: CaseIterable, Sendable {
    case glance, slowBlink, turnKnob, perkUp, lookAround, curious, watchKnob, wiggle, drift, nodOff, yawn, barrelRoll
    public var duration: Double {
        switch self {
        case .glance: 0.9
        case .slowBlink, .turnKnob: 1.2
        case .perkUp: 1.1
        case .lookAround: 2.8
        case .curious: 1.8
        case .watchKnob: 2.6
        case .wiggle, .barrelRoll: 1.7
        case .drift: 4
        case .nodOff: 3.4
        case .yawn: 3.2
        }
    }

    var isTiny: Bool { self == .glance || self == .slowBlink || self == .turnKnob }
    var isRare: Bool { self == .yawn || self == .barrelRoll }
    var weight: Double {
        switch self {
        case .glance: 3.2
        case .slowBlink: 3
        case .turnKnob: 1.8
        case .lookAround, .drift: 1.6
        case .curious: 1.4
        case .watchKnob: 1.3
        case .wiggle: 1
        case .perkUp: 0.9
        case .nodOff: 0.5
        case .yawn: 0.06
        case .barrelRoll: 0.05
        }
    }

    var secondsBetween: Double {
        switch self {
        case .glance: 10
        case .slowBlink: 18
        case .turnKnob: 22
        case .perkUp: 60
        case .curious: 70
        case .lookAround: 90
        case .watchKnob: 110
        case .wiggle: 140
        case .drift: 240
        case .nodOff: 900
        case .yawn, .barrelRoll: 14_400
        }
    }

    public func pose(at time: Double, side: Double) -> SquarePose {
        var pose = SquarePose.rest
        if self == .barrelRoll { pose[.spin] = Self.ease(min(max((time - 0.25) / 1.1, 0), 1)) * 2 * .pi }
        guard time < duration else { return pose }
        let part = time / duration
        let swell = pow(sin(part * .pi), 2)
        switch self {
        case .glance:
            pose[.turn] = side * 0.82 * swell
            pose[.tilt] = side * 0.07 * swell
            pose[.nod] = -0.15 * swell
        case .slowBlink:
            pose[.eye] = 1 - 0.94 * swell
            pose[.nod] = 0.12 * swell
            pose[.squash] = 0.015 * swell
        case .turnKnob:
            pose[.dial] += side * 0.5 * swell
            pose[.tilt] = side * 0.05 * swell
            pose[.turn] = side * 0.2 * swell
        case .perkUp:
            pose[.tilt] = sin(time * 10) * 0.1 * swell
            pose[.squash] = -0.06 * swell
            pose[.hover] = -2 * swell
            pose[.smile] = 1
        case .lookAround:
            pose[.turn] = sin(part * 2 * .pi) * 0.9
            pose[.nod] = (0.3 + 0.1 * sin(time * 3)) * sin(part * .pi)
            pose[.tilt] = 0.05 * sin(part * 2 * .pi - 0.6)
        case .curious:
            pose[.tilt] = side * 0.26 * swell
            pose[.turn] = side * 0.5 * swell
            pose[.nod] = -0.3 * swell
            pose[.eye] = 1 + 0.18 * swell
        case .watchKnob:
            let dial = sin(time * 3.2) * 0.95
            pose[.dial] += (dial + 0.5) * swell
            pose[.turn] = sin(dial * 2.35) * 0.8 * swell
            pose[.nod] = -cos(dial * 2.35) * 0.7 * swell
        case .wiggle:
            let beat = time * 7.4
            pose[.tilt] = sin(beat) * 0.17 * swell
            pose[.squash] = abs(sin(beat)) * 0.07 * swell
            pose[.lean] = sin(beat - 0.55) * 0.05 * swell
            pose[.smile] = 1
        case .drift:
            pose[.turn] = side * 0.45 * sin(part * .pi)
            pose[.lean] = side * 0.1 * sin(part * .pi)
        case .nodOff:
            let sleep = time < 2.5 ? Self.ease(min(1, time / 2.4)) : 0
            pose[.nod] = 0.9 * sleep
            pose[.tilt] = 0.2 * sleep
            pose[.hover] = time < 2.5 ? 5 * sleep : -4 * exp(-(time - 2.5) * 5)
            pose[.eye] = time < 2.5 ? 1 - 0.9 * sleep : 1.25
        case .yawn:
            let gape = pow(sin(min(1, time / 2.4) * .pi), 1.4)
            pose[.squash] = -0.15 * gape
            pose[.nod] = -0.7 * gape
            pose[.tilt] = 0.06 * sin(time * 1.5) * gape
            pose[.eye] = 1 - 0.88 * gape
            pose[.yawn] = gape
        case .barrelRoll:
            let roll = min(max((time - 0.25) / 1.1, 0), 1)
            pose[.squash] = time < 0.25 ? 0.13 : -0.05 * sin(roll * .pi)
            pose[.hover] = -16 * sin(roll * .pi)
            pose[.smile] = time > 1.35 ? 1 : 0
        }
        return pose
    }

    static func ease(_ part: Double) -> Double {
        part * part * part * (part * (6 * part - 15) + 10)
    }
}

public struct SquareTricks: Sendable {
    public static let dozesAfter = 480.0
    private var last: SquareTrick?
    private var doneAt: [SquareTrick: Double] = [:]

    public init() {}

    public mutating func pick(
        at now: Double, quiet: Double, mood: SquareMood, mind: SquareMind,
        using generator: inout some RandomNumberGenerator
    ) -> SquareTrick? {
        let choices = SquareTrick.allCases.filter { trick in
            trick != last && (mood == .lively || trick.isTiny)
                && now - (doneAt[trick] ?? -.infinity) >= trick.secondsBetween
        }
        let weights = choices.map { trick in
            let energy = max(Self.energy(quiet), mind.energy)
            let curiosity = mind.curiosity
            if trick.isTiny { return trick.weight * (1.25 - 0.5 * energy) }
            if trick.isRare { return trick.weight * (0.6 + 0.8 * curiosity) }
            let base = trick.weight * (0.25 + 1.5 * energy) * (quiet > Self.dozesAfter ? 0.4 : 1)
            let curious = [.curious, .lookAround, .watchKnob, .turnKnob].contains(trick)
            let active = [.wiggle, .barrelRoll, .drift].contains(trick)
            return base * (curious ? 0.65 + 0.7 * curiosity : 1) * (active ? 0.5 + energy : 1)
        }
        guard let lastChoice = choices.last else { return nil }
        var roll = Double.random(in: 0..<weights.reduce(0, +), using: &generator)
        let index = weights.firstIndex { weight in
            roll -= weight
            return roll < 0
        }
        let trick = index.map { choices[$0] } ?? lastChoice
        last = trick
        doneAt[trick] = now
        return trick
    }

    public static func gap(
        quiet: Double, mood: SquareMood, using generator: inout some RandomNumberGenerator
    ) -> Double {
        guard mood == .lively else { return .random(in: 60..<240, using: &generator) }
        let gap: Double =
            switch Double.random(in: 0..<1, using: &generator) {
            case ..<0.5: .random(in: 6..<20, using: &generator)
            case ..<0.82: .random(in: 20..<60, using: &generator)
            default: .random(in: 80..<230, using: &generator)
            }
        return gap * (1.55 - 0.7 * energy(quiet))
    }

    private static func energy(_ quiet: Double) -> Double {
        min(max(1 - quiet / 600, 0.2), 1)
    }
}

public struct SquareLimits: Equatable, Sendable {
    public let hovers: Bool
    public let doesTricks: Bool

    public init(reducesMotion: Bool, isLowPower: Bool, isOnBattery: Bool, secondsSinceKey: Double) {
        let isTyping = secondsSinceKey < 3
        doesTricks = !reducesMotion && !isLowPower && !isTyping
        hovers = doesTricks && !isOnBattery
    }
}

public enum SquareDrift {
    public static let reach = 200.0
    static let slowest = 4.0
    static let pointsPerSecond = 35.0

    public static func target(
        from home: CGPoint, in visibleFrame: CGRect, size: CGSize, using generator: inout some RandomNumberGenerator
    ) -> CGPoint {
        let offset = Double.random(in: -reach...reach, using: &generator)
        let below = home.y - visibleFrame.minY
        let above = visibleFrame.maxY - home.y - size.height
        let side = min(home.x - visibleFrame.minX, visibleFrame.maxX - home.x - size.width)
        let target =
            min(below, above) <= side
            ? CGPoint(x: home.x + offset, y: home.y) : CGPoint(x: home.x, y: home.y + offset)
        return PillPosition.clampedOrigin(target, in: visibleFrame, pillSize: size)
    }

    public static func duration(over distance: Double) -> Double {
        max(slowest, distance / pointsPerSecond)
    }
}

public struct SquareVariation: Equatable, Sendable {
    public let side: Double
    public let scale: Double
    public let tempo: Double

    public static func random(
        energy: Double, using generator: inout some RandomNumberGenerator
    ) -> SquareVariation {
        let level = min(max(energy, 0), 1)
        return SquareVariation(
            side: Bool.random(using: &generator) ? 1.0 : -1.0,
            scale: min(
                max(Double.random(in: 0.82...1.18, using: &generator) * (0.85 + 0.25 * level), 0.75), 1.3),
            tempo: Double.random(in: 0.88...1.18, using: &generator))
    }
}

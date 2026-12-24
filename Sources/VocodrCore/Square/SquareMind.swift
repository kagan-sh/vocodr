import Foundation

public enum SquareClick: Equatable, Sendable {
    case delighted, mild, unimpressed

    public var duration: Double { self == .delighted ? 1.05 : self == .mild ? 0.75 : 1.35 }

    public func pose(at time: Double, side: Double) -> SquarePose {
        guard time < duration else { return .rest }
        let part = time / duration
        let swell = pow(sin(part * .pi), 2)
        let values: [SquarePose.Joint: Double] =
            switch self {
            case .delighted:
                [
                    .hover: -5.5 * abs(sin(part * 2 * .pi)) * (1 - part * 0.3), .squash: -0.07 * swell,
                    .tilt: side * 0.1 * swell, .smile: swell, .eye: 1 + 0.12 * swell,
                ]
            case .mild: [.tilt: side * 0.06 * swell, .nod: -0.12 * swell, .smile: 0.65 * swell, .squash: 0.025 * swell]
            case .unimpressed:
                [
                    .turn: -side * 0.28 * swell, .tilt: -side * 0.1 * swell, .nod: 0.2 * swell,
                    .eye: 1 - 0.62 * swell, .dial: -0.5 - 0.2 * swell,
                ]
            }
        var pose = SquarePose.rest
        for (joint, value) in values { pose[joint] = value }
        return pose
    }
}

public struct SquareMind: Equatable, Sendable {
    public private(set) var energy: Double
    public private(set) var curiosity: Double
    public private(set) var habituation: Double
    private var lastTime: Double

    public init(at now: Double = 0, energy: Double = 0.25, curiosity: Double = 0.25) {
        self.energy = Self.bound(energy)
        self.curiosity = Self.bound(curiosity)
        habituation = 0
        lastTime = now
    }

    public mutating func advance(to now: Double) {
        let elapsed = now - lastTime
        guard elapsed > 0 else { return }
        let span = min(elapsed, 86_400)
        energy = Self.decay(energy, halfLife: 120, over: span)
        curiosity = Self.decay(curiosity, halfLife: 180, over: span)
        habituation = Self.bound(habituation * pow(0.5, span / 22))
        lastTime = now
    }

    public mutating func use(at now: Double) {
        advance(to: now)
        energy = Self.bound(energy + 0.22)
        curiosity = Self.bound(curiosity + 0.18)
    }

    public mutating func click(at now: Double) -> SquareClick {
        advance(to: now)
        let response: SquareClick =
            habituation < 0.33 ? .delighted : habituation < 0.68 ? .mild : .unimpressed
        habituation = Self.bound(habituation + 0.36)
        energy = Self.bound(energy + 0.2)
        curiosity = Self.bound(curiosity + 0.12)
        return response
    }

    private static func bound(_ value: Double) -> Double { min(max(value, 0), 1) }

    private static func decay(_ value: Double, halfLife: Double, over elapsed: Double) -> Double {
        bound(0.25 + (value - 0.25) * pow(0.5, elapsed / halfLife))
    }
}

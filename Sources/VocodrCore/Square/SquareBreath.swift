import Foundation

public struct SquareBreath: Equatable, Sendable {
    public let period: Double
    public let inhale: Double
    public let amplitude: Double

    public init(energy: Double, sleepy: Bool) {
        let level = min(max(energy, 0), 1)
        period = (sleepy ? 5.6 : 3.6) - 1.2 * level * (sleepy ? 0.45 : 1)
        amplitude = (sleepy ? 1.15 : 1.8) + 1.35 * level
        inhale = sleepy ? 0.42 : 0.36
    }

    public func needsRestart(from old: SquareBreath?) -> Bool {
        guard let old else { return true }
        return abs(old.inhale - inhale) > 0.001
            || abs(old.period - period) / old.period >= 0.12
            || abs(old.amplitude - amplitude) / old.amplitude >= 0.12
    }

    public var values: [Double] { [0, -amplitude, 0] }
    public var keyTimes: [Double] { [0, inhale, 1] }
}

import CoreGraphics
import Foundation

public struct SquarePulse: Equatable, Sendable {
    public let values: [Double]
    public let keyTimes: [Double]
    public let duration: Double
}

public enum SquareDrag {
    public static let maxLean = 0.32

    public static func lean(velocityX: Double) -> Double {
        min(max(-velocityX / 900, -maxLean), maxLean)
    }

    public static func steady(from lean: Double) -> SquarePulse {
        let amount = min(max(lean, -maxLean), maxLean)
        return SquarePulse(
            values: [amount, -amount * 0.22, amount * 0.08, -amount * 0.02, 0],
            keyTimes: [0, 0.25, 0.5, 0.75, 1], duration: 0.45)
    }
}

public enum SquareTravel {
    public static func plan(
        from square: CGRect, toward point: CGPoint?, side: Double, flight: Double
    ) -> (weight: SquareMotion, look: SquareMotion) {
        let trip = max(flight, 0.05)
        let settle = 0.45
        let weight = SquareMotion(sampledFrom: .rest, duration: trip + settle) { time in
            weightPose(time: time, trip: trip, settle: settle, side: side)
        }
        return (weight, lookMotion(square: square, toward: point, round: trip + settle))
    }

    private static func weightPose(time: Double, trip: Double, settle: Double, side: Double) -> SquarePose {
        var pose = SquarePose.rest
        let air = sin(min(max(time / trip, 0), 1) * .pi)
        pose[.hover] = -16 * air
        pose[.lean] = side * 0.24 * air
        if time < trip {
            if time < 0.1 {
                let progress = min(time / 0.1, 1)
                pose[.squash] = 0.13 * (1 - pow(1 - progress, 2))
            } else {
                let progress = min((time - 0.1) / 0.12, 1)
                let stretch = sin(min((time - 0.1) / max(trip - 0.1, 0.1), 1) * .pi)
                pose[.squash] = 0.13 * (1 - progress) - 0.1 * stretch * progress
            }
        } else {
            let progress = min(max((time - trip) / settle, 0), 1)
            pose[.squash] = 0.14 * exp(-progress * 5.5) * cos(progress * 12) * (1 - progress)
        }
        return pose
    }

    private static func lookMotion(square: CGRect, toward point: CGPoint?, round: Double) -> SquareMotion {
        let destination = point.map { SquareGaze.target(from: square, toward: $0) } ?? .forward
        let transitions: [(time: Double, target: SquareLookTarget)] = [
            (0, destination),
            (round, SquareLookTarget(turn: 0.62, nod: -0.05)),
            (round + 0.42, SquareLookTarget(turn: -0.62, nod: -0.05)),
            (round + 0.84, .forward),
        ]
        let start = SquarePose.rest
        return SquareMotion(sampledFrom: .rest, duration: round + 1.3) { time in
            SquareGaze.pose(from: start, transitions: transitions, micro: nil, at: time)
        }
    }
}

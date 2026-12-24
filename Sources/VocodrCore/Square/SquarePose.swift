import Foundation

public struct SquarePose: Equatable, Sendable {
    public enum Joint: Int, CaseIterable, Sendable {
        case tilt, turn, nod, gazeX, gazeY, hover, squash, lean, dial, eye, smile, yawn, spin
    }

    public static let rest = SquarePose([.dial: -0.5, .eye: 1])
    public static let dozing = SquarePose([
        .dial: -0.5, .eye: 0.13, .nod: 0.8, .gazeY: 0.8, .tilt: 0.16, .hover: 3, .squash: 0.04,
    ])
    var joints = SIMD16<Double>()

    init(_ values: [Joint: Double] = [:]) {
        for (joint, value) in values { self[joint] = value }
    }

    init(joints: SIMD16<Double>) {
        self.joints = joints
    }

    public subscript(joint: Joint) -> Double {
        get { joints[joint.rawValue] }
        set { joints[joint.rawValue] = newValue }
    }

    var lookingAhead: SquarePose {
        var pose = self
        pose[.gazeX] = self[.turn]
        pose[.gazeY] = self[.nod]
        return pose
    }

    public func scaled(toward base: SquarePose, by scale: Double) -> SquarePose {
        var pose = self
        for joint in Joint.allCases { pose[joint] = base[joint] + (self[joint] - base[joint]) * scale }
        return pose
    }
}

public struct SquareMotion: Sendable {
    public struct Moment: Equatable, Sendable {
        public let pose: SquarePose
        let velocity: SIMD16<Double>
        public static let rest = Moment(pose: .rest, velocity: SIMD16())
    }

    public static let posesPerSecond = 30
    private static let stepsPerPose = 4
    public let moments: [Moment]
    public var duration: Double { Double(moments.count - 1) / Double(Self.posesPerSecond) }
    public var end: Moment { moments[moments.count - 1] }

    public init(holding pose: SquarePose) {
        moments = [Moment(pose: pose, velocity: SIMD16())]
    }

    public init(from start: Moment, duration: Double, target: (Double) -> SquarePose) {
        let step = 1 / Double(Self.posesPerSecond * Self.stepsPerPose)
        let spin = SquarePose.Joint.spin.rawValue
        var pose = start.pose.joints
        if pose[spin] > .pi { pose[spin] -= 2 * .pi }
        var velocity = start.velocity
        var moments = [Moment(pose: SquarePose(joints: pose), velocity: velocity)]
        for tick in 1...max(1, Int((duration * Double(Self.posesPerSecond)).rounded(.up))) * Self.stepsPerPose {
            let goal = target(Double(tick) * step).lookingAhead.joints
            velocity += ((goal - pose) * Self.stiffness - velocity * Self.damping) * step
            pose += velocity * step
            if tick % Self.stepsPerPose == 0 {
                moments.append(Moment(pose: SquarePose(joints: pose), velocity: velocity))
            }
        }
        self.moments = moments
    }

    public init(sampledFrom start: Moment, duration: Double, pose: (Double) -> SquarePose) {
        guard duration > 0 else {
            moments = [start]
            return
        }
        let rate = Double(Self.posesPerSecond)
        let count = max(1, Int((duration * rate).rounded(.up)))
        var previous = start.pose
        var moments = [start]
        for tick in 1...count {
            let frame = pose(min(Double(tick) / rate, duration))
            moments.append(Moment(pose: frame, velocity: (frame.joints - previous.joints) * rate))
            previous = frame
        }
        self.moments = moments
    }

    public func moment(at time: Double) -> Moment {
        moments[min(max(Int(time * Double(Self.posesPerSecond)), 0), moments.count - 1)]
    }

    private static let stiffness = SquarePose([
        .tilt: 95, .turn: 120, .nod: 120, .gazeX: 620, .gazeY: 620, .hover: 180, .squash: 330, .lean: 90, .dial: 70,
        .eye: 620, .smile: 620, .yawn: 320, .spin: 620,
    ]).joints
    private static let damping: SIMD16<Double> = {
        let ratio = SquarePose([
            .tilt: 0.55, .turn: 0.75, .nod: 0.75, .gazeX: 0.72, .gazeY: 0.72, .hover: 0.55, .squash: 0.34, .lean: 0.5,
            .dial: 0.45, .eye: 1, .smile: 1, .yawn: 1, .spin: 1,
        ]).joints
        return ratio * stiffness.squareRoot() * 2
    }()
}

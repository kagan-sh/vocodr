import CoreGraphics
import Testing
import VocodrCore

struct SquareTests {
    // SplitMix64, so a simulated day is the same day each time.
    private struct SeededGenerator: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
    }

    @Test(arguments: [
        (Pill.idle, SquareFace.resting, false), (.listening(.dub), .hearing, false),
        (.working(.text), .thinking, false),
        (.speaking(SpeakingState()), .speaking, false), (.sending(2), .alert, true),
        (.message("No mic."), .alert, true),
        (.call(.listening), .waiting, false), (.call(.capturing), .hearing, false),
        (.call(.thinking), .thinking, false),
        (.call(.speaking), .speaking, false), (.call(.muted), .muted, true),
        (.call(.listening, notice: "Not pasted."), .waiting, true),
    ])
    func eachPillHasAFace(_ pill: Pill, _ face: SquareFace, _ needsWords: Bool) {
        #expect(SquareFace(pill) == face)
        #expect(pill.needsWords == needsWords)
    }

    @Test(arguments: SquareFace.allCases)
    func aFaceRepeatsWithoutAJump(_ face: SquareFace) {
        for joint in SquarePose.Joint.allCases {
            #expect(abs(face.pose(at: 0)[joint] - face.pose(at: SquareFace.cycle)[joint]) < 0.0001)
        }
    }

    @Test(arguments: SquareTrick.allCases)
    func aTrickEndsAtRest(_ trick: SquareTrick) {
        let motion = SquareMotion(from: .rest, duration: trick.duration + 0.8) { trick.pose(at: $0, side: 1) }
        for joint in SquarePose.Joint.allCases where joint != .spin {
            #expect(abs(motion.end.pose[joint] - SquarePose.rest[joint]) < 0.03, "\(joint)")
        }
        let next = SquareMotion(from: motion.end, duration: 1) { _ in .rest }
        #expect(abs(next.moments[0].pose[.spin]) < 0.03)
        for (pose, after) in zip(motion.moments, motion.moments.dropFirst()) {
            #expect(abs(after.pose[.spin] - pose.pose[.spin]) < 0.6)
        }
    }

    @Test func aRollCutShortTurnsBackTheShortWay() {
        let roll = SquareMotion(from: .rest, duration: 2.5) { SquareTrick.barrelRoll.pose(at: $0, side: 1) }
        let taken = roll.moment(at: 0.95)
        #expect(taken.pose[.spin] > .pi)
        let next = SquareMotion(from: taken, duration: 1) { _ in .rest }
        #expect(next.moments[0].pose[.spin] < 0)
        #expect(abs(next.end.pose[.spin]) < 0.01)
    }

    @Test func aMoveTakenOverHalfwayStartsWhereItWas() {
        let first = SquareMotion(from: .rest, duration: 2.8) { SquareTrick.lookAround.pose(at: $0, side: 1) }
        let taken = first.moment(at: 0.7)
        #expect(taken.pose[.turn] > 0.3)
        let second = SquareMotion(from: taken, duration: 1) { _ in .rest }
        #expect(second.moments[0] == taken)
        #expect(abs(second.moments[1].pose[.turn] - taken.pose[.turn]) < 0.1)
    }

    @Test func theEyesLookFirst() {
        let motion = SquareMotion(from: .rest, duration: 1) { SquareTrick.glance.pose(at: $0, side: 1) }
        let early = motion.moment(at: 0.3).pose
        #expect(early[.gazeX] > early[.turn])
    }

    @Test(arguments: [(SquareMood.lively, 40.0...60.0), (.calm, 15.0...30.0)])
    func aQuietDayHasOnlySomeTricks(_ mood: SquareMood, _ perHour: ClosedRange<Double>) {
        var generator = SeededGenerator(state: 7)
        var tricks = SquareTricks()
        var done: [SquareTrick] = []
        var now = 0.0
        while now < 8 * 3600 {
            let trick = tricks.pick(at: now, quiet: now, mood: mood, using: &generator)
            if let trick { done.append(trick) }
            now += (trick?.duration ?? 0) + SquareTricks.gap(quiet: now, mood: mood, using: &generator)
        }
        #expect(perHour.contains(Double(done.count) / 8))
        #expect(zip(done, done.dropFirst()).allSatisfy { $0 != $1 })
        #expect(done.contains(.drift) == (mood == .lively))
    }

    @Test(arguments: [
        (false, false, false, 60.0, true, true), (false, false, true, 60, false, true),
        (false, true, false, 60, false, false),
        (true, false, false, 60, false, false), (false, false, false, 1, false, false),
    ])
    func movesOnlyWhenItMay(
        _ reducesMotion: Bool, _ isLowPower: Bool, _ isOnBattery: Bool, _ sinceKey: Double, _ hovers: Bool,
        _ doesTricks: Bool
    ) {
        let limits = SquareLimits(
            reducesMotion: reducesMotion, isLowPower: isLowPower, isOnBattery: isOnBattery, secondsSinceKey: sinceKey)
        #expect(limits.hovers == hovers)
        #expect(limits.doesTricks == doesTricks)
    }

    @Test(arguments: [
        CGPoint(x: 1628, y: 24), CGPoint(x: 1628, y: 500), CGPoint(x: 24, y: 300), CGPoint(x: 800, y: 900),
    ])
    func driftsAlongItsEdgeAndNeverFar(_ home: CGPoint) {
        let screen = CGRect(x: 0, y: 0, width: 1720, height: 1000)
        let size = CGSize(width: 68, height: 65)
        var generator = SeededGenerator(state: 3)
        for _ in 0..<200 {
            let target = SquareDrift.target(from: home, in: screen, size: size, using: &generator)
            #expect(target.x == home.x || target.y == home.y)
            #expect(hypot(target.x - home.x, target.y - home.y) <= SquareDrift.reach)
            #expect(screen.contains(CGRect(origin: target, size: size)))
        }
    }

    @Test func thePillStandsBesideTheSquareOnTheSideWithRoom() {
        let screen = CGRect(x: 0, y: 0, width: 1720, height: 1000)
        let pill = CGSize(width: 300, height: 44)
        let right = CGRect(x: 1628, y: 24, width: 68, height: 65)
        let left = CGRect(x: 24, y: 500, width: 68, height: 65)
        let beforeRight = PillPosition.origin(beside: right, in: screen, pillSize: pill)
        let afterLeft = PillPosition.origin(beside: left, in: screen, pillSize: pill)
        #expect(beforeRight.x + pill.width == right.minX - 8)
        #expect(afterLeft.x == left.maxX + 8)
        #expect(afterLeft.y + pill.height / 2 == left.midY)
    }

    @Test(arguments: [0.45, 0.5, 0.55], [0.0, 1.0])
    func aWidePillNeverCoversTheSquare(x: Double, y: Double) {
        let screen = CGRect(x: 0, y: 0, width: 1024, height: 740)
        let size = CGSize(width: 68, height: 65)
        let square = CGRect(origin: PillPosition(x: x, y: y).origin(in: screen, pillSize: size), size: size)
        let pill = CGSize(width: 536, height: 44)
        let origin = PillPosition.origin(beside: square, in: screen, pillSize: pill)
        #expect(!CGRect(origin: origin, size: pill).intersects(square))
        #expect(screen.contains(CGRect(origin: origin, size: pill)))
    }

    @Test func theSquareSnapsBackToItsCorner() {
        let screen = CGRect(x: 0, y: 60, width: 1720, height: 940)
        let size = CGSize(width: 68, height: 65)
        let corner = PillPosition.resolvedOrigin(for: .corner, in: screen, pillSize: size)
        #expect(corner == CGPoint(x: 1628, y: 84))
        let near = CGPoint(x: corner.x - 8, y: corner.y + 6)
        #expect(PillPosition.from(origin: near, in: screen, pillSize: size, home: .corner) == nil)
        let middle = PillPosition.defaultOrigin(in: screen, pillSize: size)
        #expect(PillPosition.from(origin: middle, in: screen, pillSize: size, home: .corner) != nil)
    }
}

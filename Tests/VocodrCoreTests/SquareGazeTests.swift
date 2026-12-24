import CoreGraphics
import Testing
import VocodrCore

struct SquareGazeTests {
    private let square = CGRect(x: 100, y: 100, width: 61, height: 59)
    private let target = SquareGaze.target(
        from: CGRect(x: 100, y: 100, width: 61, height: 59), toward: CGPoint(x: 400, y: 300))

    @Test func eyesJumpThenHeadAndBodyFollow() throws {
        var generator = SeededGenerator(state: 1)
        let motion = try #require(
            SquareGaze.idleMotion(from: .rest, to: target, duration: 5, using: &generator))
        let first = motion.moment(at: 1.0 / 30).pose
        #expect(first[.gazeX] > target.turn * 0.7)
        #expect(abs(first[.turn]) < 0.001 && abs(first[.lean]) < 0.001)
        let headLater = motion.moment(at: 0.17).pose
        #expect(headLater[.turn] > 0.05 && headLater[.turn] < target.turn)
        #expect(abs(headLater[.lean]) < 0.001)
        #expect(motion.moment(at: 0.3).pose[.lean] > 0)
        #expect(abs(motion.moment(at: 0.5).pose[.gazeX] - target.turn) < 0.02)
    }

    @Test func microShiftsAreRareAndTiny() throws {
        var shifted = 0
        var maxDrift = 0.0
        for seed in 0..<40 {
            var generator = SeededGenerator(state: UInt64(seed) + 1)
            let motion = try #require(
                SquareGaze.idleMotion(from: .rest, to: .forward, duration: 5, using: &generator))
            let pose = motion.end.pose
            let drift = max(abs(pose[.gazeX]), abs(pose[.gazeY]))
            if drift > 0.005 {
                shifted += 1
                maxDrift = max(maxDrift, drift)
            }
        }
        #expect(shifted > 0 && shifted < 30 && maxDrift < 0.06)
    }

    @Test func aGazeShiftLooksBackAfterHalfToSixteenTenths() throws {
        for seed in 0..<20 {
            var generator = SeededGenerator(state: UInt64(seed) + 30)
            let motion = try #require(
                SquareGaze.idleMotion(
                    from: .rest, to: .forward, duration: 6, shifts: [(at: 1, side: 1)],
                    using: &generator))
            #expect(motion.moment(at: 1.1).pose[.gazeX] > 0.5)
            let returned = stride(from: 1.1, through: 3.2, by: 1.0 / 30).first {
                abs(motion.moment(at: $0).pose[.gazeX]) < 0.05
            }
            let at = returned ?? 99
            #expect(at >= 1.45 && at <= 2.75)
        }
    }

    @Test func aLookAtPointerOrFieldHoldsOneToThreeSeconds() throws {
        for seed in 0..<20 {
            var generator = SeededGenerator(state: UInt64(seed) + 60)
            let motion = try #require(
                SquareGaze.idleMotion(from: .rest, to: target, duration: 6, using: &generator))
            #expect(motion.moment(at: 0.1).pose[.gazeX] > target.turn * 0.5)
            let returned = stride(from: 0.1, through: 4.0, by: 1.0 / 30).first {
                abs(motion.moment(at: $0).pose[.gazeX]) < 0.08
            }
            let at = returned ?? 99
            #expect(at >= 0.95 && at <= 3.1)
        }
    }

    @Test func pointerAndFieldAreChosenWhenNearby() {
        let pointer = CGPoint(x: 190, y: 200)
        let field = CGRect(x: 173, y: 100, width: 300, height: 60)
        var generator = SeededGenerator(state: 3)
        let near = SquareGaze.pick(
            mode: .resting, square: square, field: nil, pointer: pointer, using: &generator)
        #expect((near?.turn ?? 0) > 0)
        let beside = SquareGaze.pick(
            mode: .resting, square: square, field: field, pointer: CGPoint(x: 2000, y: 2000), using: &generator)
        #expect(beside != nil)
        #expect(
            SquareGaze.pick(mode: .dozing, square: square, field: field, pointer: pointer, using: &generator) == nil)
        #expect(
            SquareGaze.pick(mode: .thinking, square: square, field: field, pointer: pointer, using: &generator) == nil)
    }

    @Test func dictationLooksAtFieldOnlyNowAndThen() {
        let field = CGRect(x: 173, y: 100, width: 300, height: 60)
        var hits = 0
        for seed in 0..<40 {
            var generator = SeededGenerator(state: UInt64(seed) + 20)
            if SquareGaze.pick(mode: .dictating, square: square, field: field, pointer: nil, using: &generator) != nil {
                hits += 1
            }
        }
        #expect(hits > 0 && hits < 40)
    }

    @Test func looksDoNotRepeatOnEveryWakeUp() {
        var looks = SquareLooks()
        var generator = SeededGenerator(state: 4)
        let pointer = CGPoint(x: 100, y: 100)
        var results: [Bool] = []
        for step in 0..<12 {
            let look = looks.pick(
                mode: .resting, square: square, field: nil, pointer: pointer, now: Double(step) * 15,
                using: &generator)
            results.append(look != nil)
        }
        #expect(results.contains(true))
        #expect(!zip(results, results.dropFirst()).contains { $0 && $1 })
    }

    @Test func dozingPlansNoGazeMotion() {
        var generator = SeededGenerator(state: 7)
        #expect(
            SquareGaze.idleMotion(
                from: .dozing, to: .forward, duration: 10, dozing: true, using: &generator) == nil)
    }
}

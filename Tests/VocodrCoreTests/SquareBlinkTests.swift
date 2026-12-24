import Testing
import VocodrCore

struct SquareBlinkTests {
    @Test func blinksAreIrregularSeededAndSleepy() {
        func plan(_ sleepy: Bool) -> SquareBlinkPlan {
            var generator = SeededGenerator(state: 11)
            var blinks = SquareBlinks()
            return blinks.plan(from: 0, through: 180, sleepy: sleepy, using: &generator)
        }
        let awake = plan(false)
        #expect(awake == plan(false))
        let gaps = zip(awake.blinks, awake.blinks.dropFirst()).map { $1.at - $0.at }
        #expect(!gaps.isEmpty && gaps.allSatisfy { (2.0...7.0).contains($0) })
        #expect(awake.blinks.contains { $0.dips.count > 1 } && awake.blinks.contains { $0.gazeShift != nil })
        let sleepy = plan(true)
        let awakeLength = awake.blinks.map(\.duration).reduce(0, +) / Double(awake.blinks.count)
        let sleepyLength = sleepy.blinks.map(\.duration).reduce(0, +) / Double(sleepy.blinks.count)
        #expect(sleepyLength > awakeLength)
        #expect(zip(awake.keyTimes, awake.keyTimes.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(awake.keyTimes.first == 0 && awake.keyTimes.last == 1)
    }

    @Test func dozingBlinksAreRareSlowHalfBlinks() {
        var generator = SeededGenerator(state: 11)
        var blinks = SquareBlinks()
        let plan = blinks.plan(from: 0, through: 120, sleepy: true, dozing: true, using: &generator)
        #expect(!plan.blinks.isEmpty && plan.blinks.count <= 15)
        #expect(plan.blinks.allSatisfy { $0.dips.count == 1 && $0.gazeShift == nil && $0.duration > 0.5 })
        #expect(plan.values.allSatisfy { $0 >= 0.5 && $0 <= 1 })
        #expect(plan.values.contains(0.5))
    }

    @Test func batteryBriefBlinkIsOneShortBlinkSometimesWithAGlance() {
        var withGlance = 0
        var without = 0
        for seed in 0..<80 {
            var generator = SeededGenerator(state: UInt64(seed))
            let plan = SquareBlinks.brief(using: &generator)
            #expect(plan.blinks.count == 1 && plan.blinks[0].dips.count == 1)
            #expect(plan.blinks[0].duration < 0.5 && plan.duration <= 2 && plan.values.last == 1)
            if plan.blinks[0].gazeShift != nil { withGlance += 1 } else { without += 1 }
        }
        #expect(withGlance > 0 && without > 0)
    }

    @Test func aBlinkThatDidNotFitOpensTheNextPlan() {
        var generator = SeededGenerator(state: 11)
        var blinks = SquareBlinks()
        for index in 0..<1000 {
            let plan = blinks.plan(
                from: Double(index) * 15, through: Double(index + 1) * 15, sleepy: false, using: &generator)
            #expect(plan.blinks.allSatisfy { $0.at >= 0 })
            #expect(zip(plan.keyTimes, plan.keyTimes.dropFirst()).allSatisfy(<))
        }
    }
}

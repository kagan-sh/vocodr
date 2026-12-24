import Testing
import VocodrCore

struct SquareMindTests {
    @Test func clicksHabituateAndRecover() {
        var mind = SquareMind(at: 0)
        #expect(mind.click(at: 0) == .delighted)
        #expect(mind.click(at: 0.5) == .mild)
        #expect(mind.click(at: 1) == .unimpressed)
        #expect(mind.click(at: 1.5) == .unimpressed)
        #expect(mind.click(at: 62) == .delighted)
    }

    @Test func clickResponsesLookDifferent() {
        #expect(SquareClick.delighted.pose(at: 0.3, side: 1) != SquareClick.mild.pose(at: 0.3, side: 1))
        #expect(SquareClick.mild.pose(at: 0.3, side: 1) != SquareClick.unimpressed.pose(at: 0.3, side: 1))
    }

    @Test func useRaisesEnergyAndTimeFadesIt() {
        var mind = SquareMind(at: 0)
        mind.use(at: 1)
        #expect(mind.energy > 0.25 && mind.curiosity > 0.25)
        let high = (mind.energy, mind.curiosity)
        mind.advance(to: 3600)
        #expect(mind.energy < high.0 && mind.curiosity < high.1)
        #expect((0...1).contains(mind.energy) && (0...1).contains(mind.curiosity))
        for _ in 0..<50 { mind.use(at: 3600) }
        #expect(mind.energy <= 1 && mind.curiosity <= 1)
    }

    @Test func curiosityPicksMoreInvestigatingTricks() {
        func investigating(_ curiosity: Double) -> Int {
            var tricks = SquareTricks()
            var generator = SeededGenerator(state: 9)
            var now = 0.0
            var count = 0
            let mind = SquareMind(energy: 0.25, curiosity: curiosity)
            for _ in 0..<150 {
                guard let trick = tricks.pick(at: now, quiet: 0, mood: .lively, mind: mind, using: &generator) else {
                    now += 10
                    continue
                }
                if [.curious, .lookAround, .watchKnob, .turnKnob].contains(trick) { count += 1 }
                now += trick.duration + SquareTricks.gap(quiet: now, mood: .lively, using: &generator)
            }
            return count
        }
        #expect(investigating(1) > investigating(0))
    }
}

import CoreGraphics
import Testing
import VocodrCore

struct SquareTravelTests {
    @Test func flightCrouchesStretchesSettlesThenLooksRound() {
        let square = CGRect(x: 0, y: 0, width: 61, height: 59)
        let plan = SquareTravel.plan(from: square, toward: CGPoint(x: 900, y: 600), side: 1, flight: 0.6)
        #expect(plan.weight.moment(at: 0.05).pose[.squash] > 0.02)
        #expect(plan.weight.moment(at: 0.35).pose[.squash] < 0)
        #expect(plan.weight.moment(at: 0.61).pose[.squash] > 0)
        #expect(abs(plan.weight.end.pose[.squash]) < 0.01)
        let wave = plan.look.moment(at: 0.6 + 0.45 + 0.2).pose
        #expect(abs(wave[.turn]) > 0.1 && abs(plan.look.end.pose[.turn]) < 0.01)
        let first = plan.look.moment(at: 1.0 / 30).pose
        #expect(first[.gazeX] > 0.4 && abs(first[.turn]) < 0.001)
    }

    @Test func dragLeansAgainstMotionAndSettles() {
        #expect(SquareDrag.lean(velocityX: 600) < 0 && SquareDrag.lean(velocityX: -600) > 0)
        #expect(abs(SquareDrag.lean(velocityX: 50_000)) <= SquareDrag.maxLean + 0.0001)
        let steady = SquareDrag.steady(from: 0.2)
        #expect(steady.values.first == 0.2 && steady.values.last == 0)
        #expect(steady.keyTimes.count == steady.values.count)
    }

    @Test func tricksVaryWithinNaturalLimits() {
        var generator = SeededGenerator(state: 12)
        var sides: Set<Double> = []
        for _ in 0..<40 {
            let variation = SquareVariation.random(energy: 0.5, using: &generator)
            #expect((0.75...1.3).contains(variation.scale) && (0.88...1.18).contains(variation.tempo))
            sides.insert(variation.side)
        }
        #expect(sides == [-1, 1])
    }

    @Test func thinkingLooksUpAndAwayAndRestIsForward() {
        let thinking = SquareFace.thinking.pose(at: 1)
        #expect(thinking[.nod] < -0.3 && abs(thinking[.turn]) > 0.2)
        #expect(SquareFace.resting.pose(at: 1)[.turn] == 0 && SquareFace.resting.pose(at: 1)[.nod] == 0)
    }
}

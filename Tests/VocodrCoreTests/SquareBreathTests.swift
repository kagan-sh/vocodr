import Testing
import VocodrCore

struct SquareBreathTests {
    @Test func breathIsAsymmetricSlowWhenSleepyAndLivelyAfterUse() {
        let calm = SquareBreath(energy: 0.25, sleepy: false)
        let lively = SquareBreath(energy: 1, sleepy: false)
        let sleepy = SquareBreath(energy: 0.25, sleepy: true)
        #expect(calm.keyTimes[1] < 0.5 && calm.keyTimes[1] == lively.keyTimes[1])
        #expect(calm.amplitude < 4 && lively.amplitude > calm.amplitude)
        #expect(sleepy.period > calm.period && sleepy.amplitude < calm.amplitude && lively.period < calm.period)
    }

    @Test func breathOnlyRestartsOnClearChange() {
        let calm = SquareBreath(energy: 0.25, sleepy: false)
        #expect(SquareBreath(energy: 0.26, sleepy: false).needsRestart(from: calm) == false)
        #expect(SquareBreath(energy: 0.6, sleepy: false).needsRestart(from: calm))
        #expect(SquareBreath(energy: 0.25, sleepy: true).needsRestart(from: calm))
        #expect(calm.needsRestart(from: nil))
    }
}

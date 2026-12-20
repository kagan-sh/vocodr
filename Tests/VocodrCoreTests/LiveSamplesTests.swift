import Testing
import VocodrCore

struct LiveSamplesTests {
    @Test func skipsTheSameCountAndReadsWhenMoreSamplesArrive() {
        var samples = LiveSamples()
        let first = samples.hasNew(at: 0)
        let hundred = samples.hasNew(at: 100)
        let sameHundred = samples.hasNew(at: 100)
        let next = samples.hasNew(at: 101)
        let sameNext = samples.hasNew(at: 101)
        #expect(!first)
        #expect(hundred)
        #expect(!sameHundred)
        #expect(next)
        #expect(!sameNext)
    }

    @Test func anyChangeInCountCountsAsNewSamples() {
        var samples = LiveSamples()
        let first = samples.hasNew(at: 16_000)
        let second = samples.hasNew(at: 8_000)
        let third = samples.hasNew(at: 8_001)
        #expect(first)
        #expect(second)
        #expect(third)
    }
}

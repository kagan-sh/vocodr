import Testing
import VocodrCore

struct CueTests {
    @Test(arguments: Cue.allCases)
    func aCueStartsAndEndsInSilenceWithoutClipping(_ cue: Cue) throws {
        let samples = cue.samples(rate: 48_000)
        #expect(samples.first == 0)
        #expect(try abs(#require(samples.last)) < 0.0001)
        #expect((0.4...0.6).contains(samples.map(abs).max() ?? 0))
        #expect(samples.count == Int(cue.duration * 48_000))
    }

    @Test(arguments: [(Cue.call, true), (.reply, false)])
    func aCallRisesAndAReplyFalls(_ cue: Cue, rises: Bool) {
        let samples = cue.samples(rate: 48_000)
        let first = Self.crossings(samples[2400..<4800])
        let second = Self.crossings(samples[9600..<12_000])
        #expect(rises ? second > first : second < first)
    }

    private static func crossings(_ samples: ArraySlice<Float>) -> Int {
        zip(samples, samples.dropFirst()).count { ($0 < 0) != ($1 < 0) }
    }
}

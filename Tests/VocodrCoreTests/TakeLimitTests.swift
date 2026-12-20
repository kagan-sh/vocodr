import Testing
import VocodrCore

struct TakeLimitTests {
    @Test(arguments: [
        (existing: 0, arriving: 100, allowed: 100),
        (existing: 90, arriving: 20, allowed: 10),
        (existing: 100, arriving: 20, allowed: 0),
        (existing: 120, arriving: 20, allowed: 0),
        (existing: 40, arriving: 0, allowed: 0),
        (existing: 40, arriving: -5, allowed: 0),
    ])
    func keepsOnlyWhatFitsWithinTheLimit(_ input: (existing: Int, arriving: Int, allowed: Int)) {
        let limit = TakeLimit(sampleRate: 100, seconds: 1)
        #expect(limit.allowed(existing: input.existing, arriving: input.arriving) == input.allowed)
        #expect(limit.isFull(count: input.existing + input.allowed) == (input.existing + input.allowed >= 100))
    }

    @Test func theDefaultTakeLimitIsTenMinutes() {
        let limit = TakeLimit(sampleRate: 16_000)
        #expect(limit.maxSamples == 16_000 * 600)
        #expect(TakeLimit.seconds == 600)
    }
}

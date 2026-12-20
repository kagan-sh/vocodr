import Testing
import VocodrCore

struct LevelPaceTests {
    @Test func admitsOneReportPerFrameInterval() {
        var pace = LevelPace(framesPerSecond: 20)
        let start = ContinuousClock.now
        let first = pace.admit(at: start)
        let early = pace.admit(at: start + .milliseconds(49))
        let next = pace.admit(at: start + .milliseconds(50))
        let earlyAgain = pace.admit(at: start + .milliseconds(75))
        let late = pace.admit(at: start + .milliseconds(130))
        #expect(first)
        #expect(!early)
        #expect(next)
        #expect(!earlyAgain)
        #expect(late)
    }

    @Test(arguments: [(20, 50), (25, 40), (10, 100), (0, 1000)])
    func intervalFollowsTheFramesPerSecond(_ framesPerSecond: Int, _ milliseconds: Int) {
        #expect(LevelPace(framesPerSecond: framesPerSecond).interval == .milliseconds(milliseconds))
    }
}

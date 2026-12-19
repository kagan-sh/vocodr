import Testing

@testable import VocodrCore

struct MicrophoneLifecycleTests {
    @Test func sleepTearsDownPreparedEngineAndWakeBumpsGeneration() {
        var lifecycle = MicrophoneLifecycle()
        let awake = lifecycle.demand(allowed: true, active: false)
        #expect(awake == .init(prepared: true, running: false, generation: 0))

        lifecycle.sleep()
        let sleeping = lifecycle.demand(allowed: true, active: true)
        #expect(sleeping == .init(prepared: false, running: false, generation: 0))

        lifecycle.wake()
        let woken = lifecycle.demand(allowed: true, active: false)
        #expect(woken == .init(prepared: true, running: false, generation: 1))
    }

    @Test func wakeForcesRebuildEvenWithoutSleepNotification() {
        var lifecycle = MicrophoneLifecycle()
        let before = lifecycle.demand(allowed: true, active: false)
        lifecycle.wake()
        let after = lifecycle.demand(allowed: true, active: false)
        #expect(after.generation != before.generation)
        #expect(after.prepared)
    }

    @Test func unauthorizedNeverPreparesOrRuns() {
        var lifecycle = MicrophoneLifecycle()
        #expect(lifecycle.demand(allowed: false, active: true) == .init(prepared: false, running: false, generation: 0))
        lifecycle.wake()
        #expect(lifecycle.demand(allowed: false, active: true) == .init(prepared: false, running: false, generation: 1))
    }

    @Test(arguments: [
        (true, nil as Duration?, true),
        (false, Duration.milliseconds(200), false),
        (false, Duration.milliseconds(799), false),
        (false, Duration.milliseconds(800), true),
        (false, Duration.seconds(2), true),
        (false, nil, false),
    ])
    func resetsCaptureOnTimeoutOrStalledClose(
        timedOut: Bool, closedBeforeAudioElapsed: Duration?, expected: Bool
    ) {
        #expect(
            MicrophoneLifecycle.shouldResetCapture(
                timedOut: timedOut, closedBeforeAudioElapsed: closedBeforeAudioElapsed
            ) == expected)
    }
}

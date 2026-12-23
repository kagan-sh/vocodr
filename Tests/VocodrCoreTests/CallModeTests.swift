import Testing
import VocodrCore

struct CallModeTests {
    @Test(arguments: [
        (0.2, CallPause.short),
        (1.2, .short),
        (1.7, .normal),
        (1.8, .normal),
        (2.3, .relaxed),
        (2.9, .long),
        (5.0, .patient),
    ])
    func snapsSavedCallPauseToNearestChoice(_ saved: Double, _ expected: CallPause) {
        #expect(CallPause(nearest: saved) == expected)
    }

    @Test(arguments: [
        (CallPause.short, Duration.milliseconds(1200), "1.2 s"),
        (.normal, .milliseconds(1800), "1.8 s"),
        (.relaxed, .milliseconds(2400), "2.4 s"),
        (.long, .milliseconds(3000), "3.0 s"),
        (.patient, .milliseconds(3500), "3.5 s"),
    ])
    func pauseDurationsMatchRawSeconds(_ pause: CallPause, _ duration: Duration, _ label: String) {
        #expect(pause.duration == duration)
        #expect(pause.label == label)
    }

    @Test func detectsSpeechStartAndCommitsAfterConfiguredSilencePause() {
        var detector = CallTurnDetector()
        let pause = CallPause.normal.duration

        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(0), pause: pause) == nil)
        #expect(!detector.isCapturing)

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(200), pause: pause)
                == .speechStarted)
        #expect(detector.isCapturing)

        // Brief pause under 1.8s does not commit; resuming speech resets the silence timer.
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(600), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(2000), pause: pause) == nil)
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(2200), pause: pause) == nil)

        // Exact 1.8s silence commits the turn.
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(2600), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(4399), pause: pause) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(4400), pause: pause)
                == .commitTurn)
        #expect(!detector.isCapturing)
    }

    @Test func bargeInRequiresThreeConsecutiveFramesAndCooldownBlocksPostSpeechEcho() {
        var detector = CallTurnDetector()
        let pause = CallPause.normal.duration

        // Two stray speech frames do not interrupt the agent.
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(200), pause: pause) == nil)
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(400), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: true, at: .milliseconds(600), pause: pause) == nil)
        #expect(!detector.isCapturing)

        // Agent stops speaking -> 600ms post-speech echo cooldown ignores leftover speaker echo.
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(800), pause: pause) == nil)
        #expect(detector.isInEchoCooldown(at: .milliseconds(1399)))
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(1200), pause: pause) == nil)
        #expect(!detector.isCapturing)

        // After cooldown expires, normal speech starts capture.
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(1400), pause: pause)
                == .speechStarted)
        detector.reset()

        // Three consecutive speech frames trigger barge-in and stay in capture.
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2000), pause: pause) == nil)
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2200), pause: pause) == nil)
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2400), pause: pause) == .bargeIn)
        #expect(detector.isCapturing)

        // Staying in capture while agentSpeaking is still true never re-triggers barge-in.
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2600), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(3000), pause: pause) == nil)
        // Non-monotonic timestamp does not prematurely commit.
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(2900), pause: pause) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(4800), pause: pause)
                == .commitTurn)
        #expect(!detector.isCapturing)
    }

    @Test func defaultCallShortcutIsOptionShiftSpace() {
        #expect(Shortcut.call.label == "⌥⇧Space")
    }

    @Test func muteClosesTheMicrophoneUntilUnmuted() {
        var line = CallMicrophone()
        let first = line.claimOpening()
        #expect(first)
        let repeated = line.claimOpening()
        #expect(!repeated)

        line.toggleMute()
        #expect(line.isMuted)
        #expect(!line.isOpen)
        let whileMuted = line.claimOpening()
        #expect(!whileMuted)

        line.toggleMute()
        #expect(!line.isMuted)
        #expect(!line.isOpen)
        let reopened = line.claimOpening()
        #expect(reopened)
        #expect(line.isOpen)
    }

    @Test func callAudioDetectsSignalAboveLoudnessFloor() {
        #expect(!CallAudio.hasSignal([]))
        #expect(!CallAudio.hasSignal([Float](repeating: 0, count: 16_000)))
        #expect(!CallAudio.hasSignal([Float](repeating: 0.001, count: 16_000)))
        #expect(CallAudio.hasSignal([Float](repeating: 0.01, count: 16_000)))
        #expect(CallAudio.hasSignal([0.65]))
    }

    @Test func secureInputPausesCommitsAndAnnouncesOnce() {
        var pause = CallSecurePause()
        #expect(!pause.isPaused)
        let idle = pause.update(secureInput: false)
        #expect(!idle)
        let entered = pause.update(secureInput: true)
        #expect(entered)
        #expect(pause.isPaused)
        let repeated = pause.update(secureInput: true)
        #expect(!repeated)
        let left = pause.update(secureInput: false)
        #expect(!left)
        #expect(!pause.isPaused)
        let again = pause.update(secureInput: true)
        #expect(again)
    }
}

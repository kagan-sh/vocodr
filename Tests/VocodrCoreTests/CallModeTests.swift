import Testing
import VocodrCore

struct CallModeTests {
    @Test(arguments: [
        (0.2, CallPause.short),
        (0.8, .short),
        (1.1, .normal),
        (1.2, .normal),
        (1.7, .relaxed),
        (2.1, .long),
        (4.0, .patient),
    ])
    func snapsSavedCallPauseToNearestChoice(_ saved: Double, _ expected: CallPause) {
        #expect(CallPause(nearest: saved) == expected)
    }

    @Test func pauseDurationsMatchRawSeconds() {
        #expect(CallPause.normal.duration == .milliseconds(1200))
        #expect(CallPause.short.duration == .milliseconds(800))
        #expect(CallPause.patient.duration == .milliseconds(2500))
        #expect(CallPause.normal.label == "1.2 s")
    }

    @Test func detectsSpeechStartAndCommitsAfterConfiguredSilencePause() {
        var detector = CallTurnDetector()
        let pause = CallPause.normal.duration

        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(0), pause: pause) == nil)
        #expect(!detector.isCapturing)

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(120), pause: pause)
                == .speechStarted)
        #expect(detector.isCapturing)

        // Brief pause under 1.2s does not commit; resuming speech resets the silence timer.
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(500), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(1500), pause: pause) == nil)
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(1600), pause: pause) == nil)

        // Exact 1.2s silence commits the turn.
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(2000), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(3199), pause: pause) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(3200), pause: pause)
                == .commitTurn)
        #expect(!detector.isCapturing)
    }

    @Test func bargeInRequiresTwoConsecutiveSpeechFramesWhileAgentSpeaks() {
        var detector = CallTurnDetector()
        let pause = CallPause.normal.duration

        // Single stray speech frame does not interrupt the agent.
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(100), pause: pause) == nil)
        #expect(detector.step(hasSpeech: false, isAgentSpeaking: true, at: .milliseconds(220), pause: pause) == nil)
        #expect(!detector.isCapturing)

        // Two consecutive speech frames trigger instant barge-in and begin capturing.
        #expect(detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(340), pause: pause) == nil)
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(460), pause: pause) == .bargeIn)
        #expect(detector.isCapturing)

        detector.reset()
        #expect(!detector.isCapturing)
    }

    @Test func defaultCallShortcutIsOptionShiftSpace() {
        #expect(Shortcut.call.label == "⌥⇧Space")
    }
}

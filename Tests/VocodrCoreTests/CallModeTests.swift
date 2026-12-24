import Testing
import VocodrCore

struct CallModeTests {
    @Test(arguments: [
        ("and uh", CallEnding.unfinished),
        ("and uh.", .unfinished),
        ("keeps ending the", .unfinished),
        ("keeps ending the.", .unfinished),
        ("I was going to", .unfinished),
        ("It is because", .unfinished),
        ("This is a", .unfinished),
        ("Put it on the", .unfinished),
        ("We should meet at", .unfinished),
        ("Can you pass me the", .unfinished),
        ("I think,", .unfinished),
        ("Wait...", .unfinished),
        ("Hold on…", .unfinished),
        ("uh", .unfinished),
        ("um.", .unfinished),
        ("She said and uh?", .unfinished),
        ("Done.", .finished),
        ("The tests pass.", .finished),
        ("Can you check that?", .finished),
        ("Stop!", .finished),
        ("He said \"done.\"", .finished),
        ("I fixed the bug in CallMode.swift.", .finished),
        ("Привет, как дела?", .finished),
        ("Привет.", .finished),
        ("", .unclear),
        ("   ", .unclear),
        ("Привет", .unclear),
        ("こんにちは", .unclear),
        ("maybe tomorrow", .unclear),
        ("Turn it off.", .unclear),
        ("turn it off", .unfinished),
        ("I think I’m", .unfinished),
    ])
    func judgesEndings(_ text: String, _ expected: CallEnding) {
        #expect(CallTurnJudge.ending(of: text) == expected)
    }

    private func silenceBeforeCommit(
        _ ending: CallEnding?, pace: CallPace = .balanced, afterPauses pauses: Int = 0
    ) -> Duration? {
        var detector = CallTurnDetector()
        var now = Duration.zero
        for _ in 0..<pauses {
            for (hasSpeech, wait) in [(true, 200), (false, 200), (false, 700)] {
                now += .milliseconds(wait)
                _ = detector.step(hasSpeech: hasSpeech, isAgentSpeaking: false, at: now, pace: pace)
            }
        }
        now += .milliseconds(200)
        _ = detector.step(hasSpeech: true, isAgentSpeaking: false, at: now, pace: pace)
        for tick in 0..<200 {
            let silence = Duration.milliseconds(100 * tick)
            switch detector.step(hasSpeech: false, isAgentSpeaking: false, at: now + silence, pace: pace) {
            case .probe: if let ending { detector.judge(ending) }
            case .commitTurn: return silence
            default: break
            }
        }
        return nil
    }

    @Test(arguments: [
        (CallEnding?.some(.finished), CallPace.quick, 1200), (.finished, .balanced, 1600), (.finished, .patient, 2600),
        (.unclear, .quick, 1800), (.unclear, .balanced, 2400), (.unclear, .patient, 3900),
        (.unfinished, .quick, 4500), (.unfinished, .balanced, 6000), (.unfinished, .patient, 8000),
        (nil, .balanced, 8000),
    ])
    func waitsToFitTheWords(_ ending: CallEnding?, _ pace: CallPace, _ milliseconds: Int) {
        #expect(silenceBeforeCommit(ending, pace: pace) == .milliseconds(milliseconds))
    }

    @Test(arguments: [
        (CallEnding.finished, 1, 1800), (.finished, 5, 2600), (.finished, 9, 2600),
        (.unclear, 1, 2800), (.unclear, 5, 4400), (.unclear, 9, 4400), (.unfinished, 9, 6000),
    ])
    func waitsLongerForSomeoneWhoPauses(_ ending: CallEnding, _ pauses: Int, _ milliseconds: Int) {
        #expect(silenceBeforeCommit(ending, afterPauses: pauses) == .milliseconds(milliseconds))
    }

    private func step(
        _ detector: inout CallTurnDetector, _ hasSpeech: Bool, _ seconds: Double
    ) -> CallTurnDetector.Event? {
        detector.step(hasSpeech: hasSpeech, isAgentSpeaking: false, at: .seconds(seconds), pace: .balanced)
    }

    @Test func aFourSecondPauseAfterAndUhKeepsTheTurn() {
        var detector = CallTurnDetector()
        #expect(step(&detector, true, 0) == .speechStarted)
        #expect(step(&detector, false, 1) == nil)
        #expect(step(&detector, false, 2) == .probe)
        detector.judge(CallTurnJudge.ending(of: "The dependencies we have and uh."))
        #expect(step(&detector, false, 5) == nil)
        #expect(step(&detector, true, 5.2) == nil)
        #expect(detector.isCapturing)
    }

    @Test func aLateJudgementOfAnEarlierPauseIsIgnored() {
        var detector = CallTurnDetector()
        #expect(step(&detector, true, 0) == .speechStarted)
        #expect(step(&detector, false, 1) == nil)
        #expect(step(&detector, false, 2) == .probe)
        #expect(step(&detector, true, 3) == nil)
        detector.judge(.finished)
        #expect(step(&detector, false, 4) == nil)
        #expect(step(&detector, false, 5) == .probe)
        #expect(step(&detector, false, 11) == nil)
        #expect(step(&detector, false, 12) == .commitTurn)
    }

    @Test func bargeInRequiresThreeConsecutiveFramesAndCooldownBlocksPostSpeechEcho() {
        var detector = CallTurnDetector()

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(200), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(400), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: true, at: .milliseconds(600), pace: .balanced) == nil)
        #expect(!detector.isCapturing)

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(800), pace: .balanced) == nil)
        #expect(detector.isInEchoCooldown(at: .milliseconds(1399)))
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(1200), pace: .balanced) == nil)
        #expect(!detector.isCapturing)

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(1400), pace: .balanced)
                == .speechStarted)
        detector.reset()

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2000), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2200), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2400), pace: .balanced)
                == .bargeIn)
        #expect(detector.isCapturing)

        #expect(
            detector.step(hasSpeech: true, isAgentSpeaking: true, at: .milliseconds(2600), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(3000), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(2900), pace: .balanced) == nil)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(3700), pace: .balanced)
                == .probe)
        detector.judge(.finished)
        #expect(
            detector.step(hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(4600), pace: .balanced)
                == .commitTurn)
        #expect(!detector.isCapturing)
    }

    @Test func aHeldTurnDoesNotEndUntilTheHoldReleases() {
        var detector = CallTurnDetector()
        #expect(
            detector.step(
                hasSpeech: true, isAgentSpeaking: false, at: .milliseconds(0), pace: .balanced) == .speechStarted)
        #expect(
            detector.step(
                hasSpeech: false, isAgentSpeaking: false, at: .seconds(1), pace: .balanced, isHeld: true) == nil)
        #expect(
            detector.step(
                hasSpeech: false, isAgentSpeaking: false, at: .seconds(3), pace: .balanced, isHeld: true) == nil)
        #expect(
            detector.step(
                hasSpeech: false, isAgentSpeaking: false, at: .seconds(4), pace: .balanced) == nil)
        #expect(
            detector.step(
                hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(4700), pace: .balanced) == .probe)
        detector.judge(.finished)
        #expect(
            detector.step(
                hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(5599), pace: .balanced) == nil)
        #expect(
            detector.step(
                hasSpeech: false, isAgentSpeaking: false, at: .milliseconds(5600), pace: .balanced) == .commitTurn)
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

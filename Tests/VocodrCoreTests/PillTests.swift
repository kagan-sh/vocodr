import Testing
import VocodrCore

struct PillTests {
    @Test(arguments: [
        (Status.loading, Pill.idle), (.ready, .idle), (.failed("No model."), .idle),
        (.starting, .listening(.text)), (.recording, .listening(.text)), (.transcribing, .working(.text)),
        (.sending(2), .sending(2)), (.notice("Heard nothing."), .message("Heard nothing.")),
    ])
    func followsDictationWhileSilent(_ status: Status, _ pill: Pill) {
        #expect(Pill(status: status, isSpeaking: false, voiceNotice: nil) == pill)
    }

    @Test func carriesOutputModeWhileListeningAndWorking() {
        #expect(Pill(status: .recording, isSpeaking: false, voiceNotice: nil, outputMode: .dub) == .listening(.dub))
        #expect(Pill(status: .transcribing, isSpeaking: false, voiceNotice: nil, outputMode: .dub) == .working(.dub))
        #expect(OutputMode.text.toggled == .dub)
        #expect(OutputMode.dub.toggled == .text)
    }

    @Test(arguments: [Status.loading, .ready, .failed("No model.")])
    func speaksWhenDictationIsIdle(_ status: Status) {
        #expect(Pill(status: status, isSpeaking: true, voiceNotice: nil) == .speaking(SpeakingState()))
    }

    @Test func listeningWinsOverSpeaking() {
        #expect(Pill(status: .recording, isSpeaking: true, voiceNotice: nil) == .listening(.text))
    }

    @Test func shortcutsChangeWhenTalkModifiersChange() throws {
        let commandTalk = try Shortcut(keyCode: 49, key: "Space", modifiers: .command)
        let before = PillShortcuts(pill: .listening(.text), talk: .talk)
        let after = PillShortcuts(pill: .listening(.text), talk: commandTalk)
        #expect(before != after)
        #expect(before.escapes == [[], .option])
        #expect(before.tabs == [[], .option])
        #expect(after.escapes == [[], .command])
        #expect(after.tabs == [[]])
    }

    @Test func callPhaseWinsOverNoticeAndKeepsEscape() {
        let pill = Pill(status: .notice("Not pasted."), isSpeaking: false, callPhase: .thinking, voiceNotice: nil)
        #expect(pill == .call(.thinking, notice: "Not pasted."))
        #expect(pill.escapeModifiers(talk: .talk) == [[]])
        #expect(pill.announcement == "Call mode, sending. Not pasted.")
    }

    @Test func aCallCarriesItsSpeakerOnlyWhileTheAgentSpeaks() {
        let scout = SpeakingState(speaker: SpeakerIdentity(from: "Scout"))
        #expect(
            Pill(status: .ready, isSpeaking: true, speaking: scout, callPhase: .speaking, voiceNotice: nil)
                == .call(.speaking, speaking: scout))
        #expect(
            Pill(status: .ready, isSpeaking: true, speaking: scout, callPhase: .listening, voiceNotice: nil)
                == .call(.listening))
        #expect(
            Pill(status: .ready, isSpeaking: true, speaking: scout, callPhase: .capturing, voiceNotice: nil)
                == .call(.capturing))
        #expect(
            Pill(status: .ready, isSpeaking: true, speaking: scout, callPhase: .thinking, voiceNotice: nil)
                == .call(.thinking))
        #expect(
            Pill(status: .ready, isSpeaking: true, speaking: scout, callPhase: .muted, voiceNotice: nil)
                == .call(.muted))
    }

    @Test func aCallAnnouncesTheSpeakingAgentOnceAndChangesForTheNext() {
        let scout = SpeakingState(speaker: SpeakerIdentity(from: "Scout", color: HexColor(rgb: 0x112233)))
        let builder = SpeakingState(speaker: SpeakerIdentity(from: "Builder", color: HexColor(rgb: 0x34B37E)))
        let thinking = Pill.call(.thinking)
        let first = Pill.call(.speaking, speaking: scout)
        let sameAgentNextSentence = Pill.call(
            .speaking, speaking: SpeakingState(speaker: scout.speaker, queued: 1))
        let second = Pill.call(.speaking, speaking: builder)
        let listening = Pill.call(.listening)
        #expect(first.announcement == "Call mode, Scout speaking. Speak to interrupt, or press Escape to end.")
        #expect(second.announcement == "Call mode, Builder speaking. Speak to interrupt, or press Escape to end.")
        #expect(Pill.call(.speaking).announcement == "Call mode, speaking. Speak to interrupt, or press Escape to end.")
        #expect(Pill.callSpeechAnnouncement(from: thinking, to: first) == first.announcement)
        #expect(Pill.callSpeechAnnouncement(from: first, to: sameAgentNextSentence) == nil)
        #expect(Pill.callSpeechAnnouncement(from: first, to: second) == second.announcement)
        #expect(Pill.callSpeechAnnouncement(from: second, to: listening) == nil)
        #expect(listening.announcement == "Call mode active. Listening. Press Escape to end.")
    }

    @Test func muteKeyIsOfferedOnlyDuringACall() {
        #expect(PillShortcuts(pill: .call(.listening), talk: .talk).offersMute)
        #expect(PillShortcuts(pill: .call(.muted), talk: .talk).offersMute)
        #expect(!PillShortcuts(pill: .listening(.text), talk: .talk).offersMute)
        #expect(!PillShortcuts(pill: .idle, talk: .talk).offersMute)
        #expect(Shortcut.mute.label == "⌥⇧M")
    }

    @Test func mutedCallKeepsEscapeAndAnnouncesOnlyTheChange() {
        #expect(Pill.call(.muted).escapeModifiers(talk: .talk) == [[]])
        #expect(Pill.call(.muted).announcement == "Call mode, microphone muted. Press Escape to end.")
        #expect(Pill.muteAnnouncement(from: .capturing, to: .muted) == "Microphone muted")
        #expect(Pill.muteAnnouncement(from: .muted, to: .speaking) == "Microphone on")
        #expect(Pill.muteAnnouncement(from: .muted, to: .muted) == nil)
        #expect(Pill.muteAnnouncement(from: .listening, to: .capturing) == nil)
    }

    @Test func workingAndMessagesWinOverSpeaking() {
        #expect(Pill(status: .transcribing, isSpeaking: true, voiceNotice: nil) == .working(.text))
        #expect(Pill(status: .sending(3), isSpeaking: true, voiceNotice: "Skipped.") == .sending(3))
        #expect(Pill(status: .notice("Not pasted."), isSpeaking: true, voiceNotice: nil) == .message("Not pasted."))
    }

    @Test func aVoiceNoticeShowsOverSpeakingButNotOverATake() {
        #expect(Pill(status: .ready, isSpeaking: true, voiceNotice: "Skipped.") == .message("Skipped."))
        #expect(Pill(status: .recording, isSpeaking: true, voiceNotice: "Skipped.") == .listening(.text))
    }

    @Test(arguments: [Pill.idle, .working(.text), .working(.dub), .message("Heard nothing.")])
    func leavesEscapeToOtherAppsUnlessThePillOffersIt(_ pill: Pill) {
        #expect(pill.escapeModifiers(talk: .talk).isEmpty)
    }

    @Test(arguments: [
        Pill.speaking(SpeakingState()), .call(.listening), .call(.speaking), .sending(3), .sending(1),
    ])
    func takesPlainEscapeWhileSpeakingOrSending(_ pill: Pill) {
        #expect(pill.escapeModifiers(talk: .talk) == [[]])
    }

    @Test func takesEscapeAndTabWithAndWithoutTheTalkModifiersWhileListening() throws {
        #expect(Pill.listening(.text).escapeModifiers(talk: .talk) == [[], .option])
        #expect(Pill.listening(.text).tabModifiers(talk: .talk) == [[], .option])
        #expect(Pill.listening(.dub).tabModifiers(talk: .talk) == [[], .option])
        let commandTalk = try Shortcut(keyCode: 49, key: "Space", modifiers: .command)
        #expect(Pill.listening(.text).tabModifiers(talk: commandTalk) == [[]])
    }

    @Test(arguments: [
        Pill.idle, .working(.text), .working(.dub), .speaking(SpeakingState()), .sending(2), .message("Done."),
    ])
    func leavesTabToOtherAppsUnlessListening(_ pill: Pill) {
        #expect(pill.tabModifiers(talk: .talk).isEmpty)
    }

    @Test func dictationStartedMidSpeechTakesEscapeForTheTake() {
        let pill = Pill(status: .recording, isSpeaking: true, voiceNotice: nil)
        #expect(pill.escapeModifiers(talk: .talk) == [[], .option])
    }

    @Test func announcesEveryStateButIdle() {
        #expect(Pill.idle.announcement == nil)
        #expect(Pill.listening(.text).announcement == "Listening")
        #expect(Pill.listening(.dub).announcement == "Listening, Dub mode")
        #expect(Pill.working(.text).announcement == "Transcribing")
        #expect(Pill.working(.dub).announcement == "Dubbing")
        #expect(Pill.speaking(SpeakingState()).announcement == "Speaking. Press Escape to stop.")
        #expect(
            Pill.speaking(SpeakingState(speaker: SpeakerIdentity(from: "Scout"), queued: 2)).announcement
                == "Speaking from Scout, 2 waiting. Press Escape to skip, double Escape to stop all.")
        #expect(Pill(status: .ready, isSpeaking: false, callPhase: .listening, voiceNotice: nil) == .call(.listening))
        #expect(
            Pill(status: .notice("Mic denied."), isSpeaking: false, callPhase: .listening, voiceNotice: nil)
                == .call(.listening, notice: "Mic denied."))
        #expect(Pill.call(.listening).announcement == "Call mode active. Listening. Press Escape to end.")
        #expect(Pill.call(.speaking).announcement == "Call mode, speaking. Speak to interrupt, or press Escape to end.")
        let lock = LockName(app: "Kagan", place: "Message", processID: 1)
        #expect(
            Pill(status: .notice("Kept."), isSpeaking: false, callPhase: .listening, callLock: lock, voiceNotice: nil)
                == .call(.listening, notice: "Kept.", lock: lock))
        #expect(
            Pill.call(.listening, notice: "Kept.", lock: lock).announcement
                == "Call mode active. Listening. Press Escape to end. Locked to Kagan, Message. Kept.")
        #expect(Pill.lockAnnouncement(nil) == "Unlocked. Following focus.")
        #expect(Pill.sending(3).announcement == "Sending in 3. Press Escape to stop.")
        #expect(Pill.sending(2).announcement == "2")
        #expect(Pill.sending(2).label == "Sending in 2. Press Escape to stop.")
        #expect(Pill.listening(.dub).label == "Listening, Dub mode")
        #expect(Pill.message("Not pasted.").announcement == "Not pasted.")
    }
}

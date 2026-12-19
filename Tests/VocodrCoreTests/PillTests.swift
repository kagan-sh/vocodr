import Testing
import VocodrCore

struct PillTests {
    @Test(arguments: [
        (Status.loading, Pill.idle), (.ready, .idle), (.failed("No model."), .idle),
        (.starting, .listening), (.recording, .listening), (.transcribing, .working), (.sending(2), .sending(2)),
        (.notice("Heard nothing."), .message("Heard nothing.")),
    ])
    func followsDictationWhileSilent(_ status: Status, _ pill: Pill) {
        #expect(Pill(status: status, isSpeaking: false, voiceNotice: nil) == pill)
    }

    @Test(arguments: [Status.loading, .ready, .failed("No model.")])
    func speaksWhenDictationIsIdle(_ status: Status) {
        #expect(Pill(status: status, isSpeaking: true, voiceNotice: nil) == .speaking)
    }

    @Test func listeningWinsOverSpeaking() {
        #expect(Pill(status: .recording, isSpeaking: true, voiceNotice: nil) == .listening)
    }

    @Test func workingAndMessagesWinOverSpeaking() {
        #expect(Pill(status: .transcribing, isSpeaking: true, voiceNotice: nil) == .working)
        #expect(Pill(status: .sending(3), isSpeaking: true, voiceNotice: "Skipped.") == .sending(3))
        #expect(Pill(status: .notice("Not pasted."), isSpeaking: true, voiceNotice: nil) == .message("Not pasted."))
    }

    @Test func aVoiceNoticeShowsOverSpeakingButNotOverATake() {
        #expect(Pill(status: .ready, isSpeaking: true, voiceNotice: "Skipped.") == .message("Skipped."))
        #expect(Pill(status: .recording, isSpeaking: true, voiceNotice: "Skipped.") == .listening)
    }

    @Test(arguments: [Pill.idle, .working, .message("Heard nothing.")])
    func leavesEscapeToOtherAppsUnlessThePillOffersIt(_ pill: Pill) {
        #expect(pill.escapeModifiers(talk: .talk).isEmpty)
    }

    @Test(arguments: [Pill.speaking, .sending(3), .sending(1)])
    func takesPlainEscapeWhileSpeakingOrSending(_ pill: Pill) {
        #expect(pill.escapeModifiers(talk: .talk) == [[]])
    }

    @Test func takesEscapeWithAndWithoutTheTalkModifiersWhileListening() {
        #expect(Pill.listening.escapeModifiers(talk: .talk) == [[], .option])
    }

    @Test func dictationStartedMidSpeechTakesEscapeForTheTake() {
        let pill = Pill(status: .recording, isSpeaking: true, voiceNotice: nil)
        #expect(pill.escapeModifiers(talk: .talk) == [[], .option])
    }

    @Test func announcesEveryStateButIdle() {
        #expect(Pill.idle.announcement == nil)
        #expect(Pill.listening.announcement == "Listening")
        #expect(Pill.speaking.announcement == "Speaking. Press Escape to stop.")
        #expect(Pill.sending(3).announcement == "Sending in 3. Press Escape to stop.")
        #expect(Pill.sending(2).announcement == "2")
        #expect(Pill.message("Not pasted.").announcement == "Not pasted.")
    }
}

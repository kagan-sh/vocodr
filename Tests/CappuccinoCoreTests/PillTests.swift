import CappuccinoCore
import Testing

struct PillTests {
    @Test(arguments: [
        (Status.loading, Pill.idle), (.ready, .idle), (.failed("No model."), .idle),
        (.starting, .listening), (.recording, .listening), (.transcribing, .working), (.notice("Heard nothing."), .message("Heard nothing.")),
    ])
    func followsDictationWhileSilent(_ status: Status, _ pill: Pill) {
        #expect(Pill(status: status, isSpeaking: false) == pill)
    }

    @Test(arguments: [Status.loading, .ready, .failed("No model.")])
    func speaksWhenDictationIsIdle(_ status: Status) {
        #expect(Pill(status: status, isSpeaking: true) == .speaking)
    }

    @Test func listeningWinsOverSpeaking() {
        #expect(Pill(status: .recording, isSpeaking: true) == .listening)
    }

    @Test func workingAndMessagesWinOverSpeaking() {
        #expect(Pill(status: .transcribing, isSpeaking: true) == .working)
        #expect(Pill(status: .notice("Not pasted."), isSpeaking: true) == .message("Not pasted."))
    }

    @Test(arguments: [Pill.idle, .listening, .working, .message("Heard nothing.")])
    func leavesEscapeToOtherAppsUnlessSpeaking(_ pill: Pill) {
        #expect(!pill.takesEscape)
    }

    @Test func takesEscapeWhileSpeaking() {
        #expect(Pill.speaking.takesEscape)
    }

    @Test func releasesEscapeWhenDictationStartsMidSpeech() {
        #expect(!Pill(status: .recording, isSpeaking: true).takesEscape)
    }

    @Test func announcesEveryStateButIdle() {
        #expect(Pill.idle.announcement == nil)
        #expect(Pill.listening.announcement == "Listening")
        #expect(Pill.speaking.announcement == "Speaking. Press Escape to stop.")
        #expect(Pill.message("Not pasted.").announcement == "Not pasted.")
    }
}

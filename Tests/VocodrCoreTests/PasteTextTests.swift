import Foundation
import Testing
import VocodrCore

struct PasteTextTests {
    @Test func appendsTheVoiceLineAfterOneSpace() {
        #expect(PasteText.compose("Fix the build.", addingVoiceLine: true) == "Fix the build. " + PasteText.voiceLine)
    }

    @Test func trimsTheTranscript() {
        #expect(PasteText.compose("  hello\n", addingVoiceLine: true) == "hello " + PasteText.voiceLine)
    }

    @Test func leavesTheVoiceLineOutWhenTurnedOff() {
        #expect(PasteText.compose(" Fix the build. ", addingVoiceLine: false) == "Fix the build.")
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func pastesNothingWithoutWords(_ transcript: String) {
        #expect(PasteText.compose(transcript, addingVoiceLine: true) == nil)
    }
}

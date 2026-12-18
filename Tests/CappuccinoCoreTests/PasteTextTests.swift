import CappuccinoCore
import Foundation
import Testing

struct PasteTextTests {
    @Test func appendsTheVoiceLineAfterOneSpace() {
        #expect(PasteText.compose("Fix the build.") == "Fix the build. " + PasteText.voiceLine)
    }

    @Test func trimsTheTranscript() {
        #expect(PasteText.compose("  hello\n") == "hello " + PasteText.voiceLine)
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func pastesNothingWithoutWords(_ transcript: String) {
        #expect(PasteText.compose(transcript) == nil)
    }

    @Test func voiceLineMatchesThePlan() throws {
        let plan = URL(filePath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "PLAN.md")
        let lines = try String(contentsOf: plan, encoding: .utf8).components(separatedBy: "\n")
        let heading = try #require(lines.firstIndex(of: "## Voice line added to every paste"))
        let block = lines[(heading + 1)...].prefix { !$0.isEmpty }
        #expect(block.joined(separator: " ") == PasteText.voiceLine)
    }
}

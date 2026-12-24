import Testing
import VocodrCore

struct KeptTakeTests {
    private struct Failure: Error {}

    @Test func keepsTheAudioWhenTranscriptionFails() async {
        let (kept, outcome) = await KeptTake.audio([0.1, 0.2]).paste(
            transcribe: { _ in throw Failure() }, paste: { _ in Issue.record("pasted without text") })
        #expect(kept == .audio([0.1, 0.2]))
        guard case .failed(let error) = outcome else {
            Issue.record("not failed: \(outcome)")
            return
        }
        #expect(error is Failure)
    }

    @Test func keepsTheTextWhenThePasteFails() async {
        let (kept, outcome) = await KeptTake.audio([0.1]).paste(
            transcribe: { _ in "Fix the build." }, paste: { _ in throw Failure() })
        #expect(kept == .text("Fix the build."))
        guard case .failed = outcome else {
            Issue.record("not failed: \(outcome)")
            return
        }
    }

    @Test func keepsThePastedTextForAnotherPaste() async {
        var pasted: [String] = []
        let (kept, outcome) = await KeptTake.audio([0.1]).paste(
            transcribe: { _ in "Fix the build." }, paste: { pasted.append($0) })
        #expect(kept == .text("Fix the build."))
        #expect(pasted == ["Fix the build."])
        guard case .pasted = outcome else {
            Issue.record("not pasted: \(outcome)")
            return
        }
    }

    @Test func keptTextIsPastedWithoutTranscribingAgain() async {
        var pasted: [String] = []
        let (kept, _) = await KeptTake.text("Fix the build.").paste(
            transcribe: { _ in
                Issue.record("transcribed again")
                return nil
            },
            paste: { pasted.append($0) })
        #expect(kept == .text("Fix the build."))
        #expect(pasted == ["Fix the build."])
    }

    @Test func keepsNothingWhenNobodySpoke() async {
        let (kept, outcome) = await KeptTake.audio([0]).paste(
            transcribe: { _ in nil }, paste: { _ in Issue.record("pasted without text") })
        #expect(kept == nil)
        guard case .heardNothing = outcome else {
            Issue.record("not heard nothing: \(outcome)")
            return
        }
    }
}

struct KeptTakesTests {
    @Test func keepsTheLastThreeNewestFirst() {
        var kept = KeptTakes()
        for text in ["one", "two", "three", "four"] { kept.add(.text(text)) }
        #expect(kept.entries.map(\.take) == [.text("four"), .text("three"), .text("two")])
        #expect(Set(kept.entries.map(\.id)).count == 3)
    }

    @Test func aTakeKeepsItsPlaceWhenItGetsItsWords() {
        var kept = KeptTakes()
        let first = kept.add(.audio([0.1]))
        kept.add(.text("two"))
        kept.update(first, to: .text("one"))
        #expect(kept.entries.map(\.take) == [.text("two"), .text("one")])
        kept.update(first, to: nil)
        #expect(kept.entries.map(\.take) == [.text("two")])
    }

    @Test(arguments: [
        (KeptTake.audio([0.1]), "Not transcribed yet"),
        (.text("Fix the\n  build. \(PasteText.voiceLine)"), "Fix the build."),
        (.text(String(repeating: "a", count: 60)), String(repeating: "a", count: 47) + "…"),
    ])
    func labelsATakeByItsWords(_ take: KeptTake, _ label: String) {
        #expect(take.label == label)
    }
}

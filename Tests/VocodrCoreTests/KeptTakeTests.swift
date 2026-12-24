import Foundation
import Testing
import VocodrCore

struct KeptTakeTests {
    private struct Failure: Error {}

    private func message(_ text: String, photos: [URL] = []) -> Message {
        Message(photos: photos, text: text)
    }

    @Test func keepsTheAudioWhenTranscriptionFails() async {
        let (kept, outcome) = await KeptTake.audio([0.1, 0.2], marks: []).paste(
            transcribe: { _, _ in throw Failure() }, paste: { _ in Issue.record("pasted without text") })
        #expect(kept == .audio([0.1, 0.2], marks: []))
        guard case .failed(let error) = outcome else {
            Issue.record("not failed: \(outcome)")
            return
        }
        #expect(error is Failure)
    }

    @Test func keepsTheTextWhenThePasteFails() async {
        let (kept, outcome) = await KeptTake.audio([0.1], marks: []).paste(
            transcribe: { _, _ in self.message("Fix the build.") }, paste: { _ in throw Failure() })
        #expect(kept == .message(message("Fix the build.")))
        guard case .failed = outcome else {
            Issue.record("not failed: \(outcome)")
            return
        }
    }

    @Test func keepsThePastedTextForAnotherPaste() async {
        var pasted: [Message] = []
        let (kept, outcome) = await KeptTake.audio([0.1], marks: []).paste(
            transcribe: { _, _ in self.message("Fix the build.") }, paste: { pasted.append($0) })
        #expect(kept == .message(message("Fix the build.")))
        #expect(pasted == [message("Fix the build.")])
        guard case .pasted = outcome else {
            Issue.record("not pasted: \(outcome)")
            return
        }
    }

    @Test func keepsPhotosAndWordsTogetherWhenThePasteFails() async {
        let photo = URL(filePath: "/tmp/shot.png")
        let expected = message("This [1] button is too small.", photos: [photo])
        let (kept, outcome) = await KeptTake.audio([0.1], marks: [Mark(sample: 40, photo: photo, number: 1)]).paste(
            transcribe: { _, marks in
                self.message("This [1] button is too small.", photos: marks.map(\.photo))
            },
            paste: { _ in throw Failure() })
        #expect(kept == .message(expected))
        guard case .failed = outcome else {
            Issue.record("not failed: \(outcome)")
            return
        }
    }

    @Test func keptMessageIsPastedWithoutTranscribingAgain() async {
        var pasted: [Message] = []
        let keptMessage = message("Fix the build.")
        let (kept, _) = await KeptTake.message(keptMessage).paste(
            transcribe: { _, _ in
                Issue.record("transcribed again")
                return nil
            },
            paste: { pasted.append($0) })
        #expect(kept == .message(keptMessage))
        #expect(pasted == [keptMessage])
    }

    @Test func keepsNothingWhenNobodySpoke() async {
        let (kept, outcome) = await KeptTake.audio([0], marks: []).paste(
            transcribe: { _, _ in nil }, paste: { _ in Issue.record("pasted without text") })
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
        for text in ["one", "two", "three", "four"] {
            kept.add(.message(Message(photos: [], text: text)))
        }
        #expect(
            kept.entries.map(\.take) == [
                .message(Message(photos: [], text: "four")),
                .message(Message(photos: [], text: "three")),
                .message(Message(photos: [], text: "two")),
            ])
        #expect(Set(kept.entries.map(\.id)).count == 3)
    }

    @Test func aTakeKeepsItsPlaceWhenItGetsItsWords() {
        var kept = KeptTakes()
        let first = kept.add(.audio([0.1], marks: []))
        kept.add(.message(Message(photos: [], text: "two")))
        kept.update(first, to: .message(Message(photos: [], text: "one")))
        #expect(
            kept.entries.map(\.take) == [
                .message(Message(photos: [], text: "two")),
                .message(Message(photos: [], text: "one")),
            ])
        kept.update(first, to: nil)
        #expect(kept.entries.map(\.take) == [.message(Message(photos: [], text: "two"))])
    }

    @Test func photosOfKeptTakesAreKnown() {
        let first = URL(filePath: "/tmp/one.png")
        let second = URL(filePath: "/tmp/two.png")
        var kept = KeptTakes()
        kept.add(.audio([0.1], marks: [Mark(sample: 0, photo: first, number: 1)]))
        kept.add(.message(Message(photos: [second], text: "two")))
        #expect(kept.photos == [first, second])
    }

    @Test(arguments: [
        (KeptTake.audio([0.1], marks: []), "Not transcribed yet"),
        (.message(Message(photos: [], text: "Fix the\n  build. \(PasteText.voiceLine)")), "Fix the build."),
        (
            .message(Message(photos: [], text: String(repeating: "a", count: 60))),
            String(repeating: "a", count: 47) + "…"
        ),
        (.message(Message(photos: [URL(filePath: "/tmp/a.png")], text: "")), "1 photo"),
    ])
    func labelsATakeByItsWords(_ take: KeptTake, _ label: String) {
        #expect(take.label == label)
    }
}

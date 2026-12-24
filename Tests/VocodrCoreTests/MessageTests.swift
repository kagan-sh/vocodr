import Foundation
import Testing
import VocodrCore

struct MessageTests {
    private let one = URL(filePath: "/full/path/one.png")
    private let two = URL(filePath: "/full/path/two.png")

    @Test func photosComeBeforeTheWordsAndPhotosAlonePasteAlone() {
        #expect(
            Message(photos: [one, two], text: "").pieces(addingVoiceLine: true) == [.file(one), .file(two)])
        #expect(
            Message(photos: [one], text: " This [1] is small. ").pieces(addingVoiceLine: false)
                == [.file(one), .text("This [1] is small.")])
        #expect(Message(photos: [], text: "").pieces(addingVoiceLine: true).isEmpty)
    }

    @Test func threadTextPutsEachPhotoPathOnItsOwnLineAfterTheWords() {
        let message = Message(photos: [one, two], text: "This [1] is too small.")
        #expect(
            message.threadText(addingVoiceLine: false)
                == "This [1] is too small.\n[1] /full/path/one.png\n[2] /full/path/two.png")
        let numbered = Message(photos: [one, two], text: "This [2] is too small.", numbers: [2, 9])
        #expect(
            numbered.threadText(addingVoiceLine: false)
                == "This [2] is too small.\n[2] /full/path/one.png\n[9] /full/path/two.png")
        #expect(
            Message(photos: [one], text: "").threadText(addingVoiceLine: true)
                == "[1] /full/path/one.png")
        #expect(Message(photos: [], text: "").threadText(addingVoiceLine: true) == nil)
    }

    @Test func callMessageMovesOldMarksBeforeTheFirstWord() throws {
        let transcript = Transcript(
            text: "hello world",
            words: [
                SpokenWord(text: "hello", start: 100, end: 200),
                SpokenWord(text: "world", start: 300, end: 400),
            ]
        )
        let message = try #require(
            transcript.callMessage(marks: [Mark(sample: 50, photo: one, number: 2)], first: 200))
        #expect(message.text == "[2] hello world")
        #expect(message.photos == [one])
    }

    @Test func textTurnsKeepTheShortWaitAndPhotoTurnsWaitLonger() {
        #expect(PasteTiming.betweenPastes == .milliseconds(300))
        #expect(PasteTiming.waitBeforeReturn(for: Message(photos: [], text: "hello")) == .milliseconds(80))
        #expect(PasteTiming.waitBeforeReturn(for: Message(photos: [one], text: "hello")) == .milliseconds(500))
    }

    @Test func callMessageWithNoWordsIsNilSoMarksWaitForTheNextTurn() {
        let empty = Transcript(text: "", words: [])
        #expect(empty.callMessage(marks: [Mark(sample: 50, photo: one, number: 2)], first: 100) == nil)
        #expect(Transcript(text: "hello", words: []).callMessage(marks: [], first: 0)?.text == "hello")
    }
}

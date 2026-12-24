import Foundation
import Testing
import VocodrCore

struct TranscriptTests {
    private let transcript = Transcript(
        text: "This button is too small.",
        words: [
            SpokenWord(text: "This", start: 100, end: 200),
            SpokenWord(text: "button", start: 300, end: 400),
            SpokenWord(text: "is", start: 500, end: 600),
            SpokenWord(text: "too", start: 700, end: 800),
            SpokenWord(text: "small.", start: 900, end: 1000),
        ]
    )

    private func text(at samples: Int...) -> String {
        transcript.message(
            marks: samples.enumerated().map {
                Mark(sample: $0.element, photo: photo($0.offset), number: $0.offset + 1)
            }
        ).text
    }

    private func photo(_ index: Int) -> URL {
        URL(filePath: "/tmp/photo-\(index).png")
    }

    @Test func placesMarksBeforeBetweenInsideAndAfterWords() {
        #expect(text(at: 50) == "[1] This button is too small.")
        #expect(text(at: 250) == "This [1] button is too small.")
        #expect(text(at: 350) == "This [1] button is too small.")
        #expect(text(at: 1000) == "This button is too small. [1]")
        #expect(text(at: 450, 850) == "This button [1] is too [2] small.")
    }

    @Test func placesTwoMarksOnOneWordInOrder() {
        #expect(text(at: 310, 390) == "This [1] [2] button is too small.")
    }

    @Test func placesAMarkInSilenceBeforeTheNextWord() {
        #expect(text(at: 250) == "This [1] button is too small.")
        #expect(text(at: 1050) == "This button is too small. [1]")
    }

    @Test func placesAnOldMarkBeforeTheFirstWord() {
        #expect(text(at: -500) == "[1] This button is too small.")
    }

    @Test func noMarksLeavesTheTextUnchanged() {
        let odd = Transcript(
            text: "  Exact,  text!\n",
            words: [SpokenWord(text: "other", start: 0, end: 10)]
        )
        let message = odd.message(marks: [])
        #expect(message.text == "  Exact,  text!\n")
        #expect(message.photos.isEmpty)
    }

    @Test(arguments: [
        (["vocoder": "Vocodr", "caden": "Kagan"], "Vocodr [1] and Kagan"),
        (["vocoder and": "Vocodr plus"], "vocoder [1] and caden"),
    ])
    func dictionaryFixesEachSideOfANumberButNotAPhraseItSplits(_ fixes: [String: String], _ expected: String) throws {
        var dictionary = CustomDictionary()
        for (heard, wanted) in fixes { try dictionary.add(aliases: [heard], replacement: wanted) }
        let words = Transcript(
            text: "vocoder and caden",
            words: [
                SpokenWord(text: "vocoder", start: 0, end: 100),
                SpokenWord(text: "and", start: 200, end: 300),
                SpokenWord(text: "caden", start: 400, end: 500),
            ]
        )
        let message = words.message(
            marks: [Mark(sample: 150, photo: photo(0), number: 1)], dictionary: dictionary)
        #expect(message.text == expected)
        #expect(message.photos == [photo(0)])
    }

    @Test func noWordsLeavesAMessageWithPhotosAlone() {
        let message = Transcript(text: "", words: []).message(
            marks: [Mark(sample: 10, photo: photo(0), number: 1)])
        #expect(message.text.isEmpty)
        #expect(message.photos == [photo(0)])
    }

    @Test func numbersComeFromTheMarkNotTheListPlace() {
        let message = transcript.message(marks: [
            Mark(sample: 250, photo: photo(0), number: 4),
            Mark(sample: 750, photo: photo(1), number: 7),
        ])
        #expect(message.text == "This [4] button is [7] too small.")
        let lonely = Transcript(text: "", words: []).message(
            marks: [Mark(sample: 0, photo: photo(0), number: 3)])
        #expect(lonely.text.isEmpty)
        #expect(lonely.photos == [photo(0)])
    }

    @Test func photosFollowTheMarkOrder() {
        let message = transcript.message(marks: [
            Mark(sample: 250, photo: photo(0), number: 1),
            Mark(sample: 750, photo: photo(1), number: 2),
        ])
        #expect(message.photos == [photo(0), photo(1)])
        #expect(message.text == "This [1] button is [2] too small.")
    }
}

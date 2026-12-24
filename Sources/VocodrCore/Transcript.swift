import Foundation

public struct SpokenWord: Equatable, Sendable {
    public let text: String
    public let start, end: Int

    public init(text: String, start: Int, end: Int) {
        self.text = text
        self.start = start
        self.end = end
    }
}

public struct Transcript: Equatable, Sendable {
    public let text: String
    public let words: [SpokenWord]

    public init(text: String, words: [SpokenWord]) {
        self.text = text
        self.words = words
    }

    public func message(marks: [Mark], dictionary: CustomDictionary = CustomDictionary()) -> Message {
        Message(
            photos: marks.map(\.photo), text: annotated(marks, dictionary: dictionary),
            numbers: marks.map(\.number))
    }

    private func annotated(_ marks: [Mark], dictionary: CustomDictionary) -> String {
        guard !marks.isEmpty else { return dictionary.apply(to: text) }
        guard !words.isEmpty else {
            let base = dictionary.apply(to: text)
            guard !base.isEmpty else { return "" }
            return ([base] + marks.map { "[\($0.number)]" }).joined(separator: " ")
        }
        var parts: [String] = []
        var stretch: [String] = []
        var next = 0
        func flush() {
            let fixed = dictionary.apply(to: stretch.joined(separator: " "))
            if !fixed.isEmpty { parts.append(fixed) }
            stretch.removeAll(keepingCapacity: true)
        }
        for word in words {
            while next < marks.count, marks[next].sample < word.end {
                flush()
                parts.append("[\(marks[next].number)]")
                next += 1
            }
            stretch.append(word.text)
        }
        flush()
        while next < marks.count {
            parts.append("[\(marks[next].number)]")
            next += 1
        }
        return parts.joined(separator: " ")
    }
}

public struct Message: Equatable, Sendable {
    public let photos: [URL]
    public let text: String
    public let numbers: [Int]

    public init(photos: [URL], text: String, numbers: [Int]? = nil) {
        self.photos = photos
        self.text = text
        if let numbers, numbers.count == photos.count {
            self.numbers = numbers
        } else {
            self.numbers = photos.indices.map { $0 + 1 }
        }
    }
}

import Foundation

public enum CallEnding: Equatable, Sendable {
    case unfinished
    case finished
    case unclear

    func wait(afterPauses pauses: Int) -> Duration {
        switch self {
        case .finished: .milliseconds(1600 + 200 * pauses)
        case .unclear: .milliseconds(2400 + 400 * pauses)
        case .unfinished: .seconds(6)
        }
    }
}

public enum CallTurnJudge {
    private static let closing: Set<Character> = ["\"", "'", "”", "’", ")", "]", "}"]
    private static let punctuation = CharacterSet(charactersIn: ".,!?;:\"'“”‘’()[]{}-—…")
    private static let openWords: Set<String> = [
        "a", "an", "the", "my", "your", "our", "their", "i", "i'm", "we're", "they're",
        "and", "or", "but", "nor", "because", "cause", "whereas", "if", "unless", "than",
        "at", "between", "during", "for", "from", "into", "of", "onto", "per", "to", "toward", "towards", "via", "with",
        "um", "umm", "uh", "uhh", "uhm", "er", "erm", "hmm", "mm", "mmm",
    ]
    private static let oftenOpenWords: Set<String> = [
        "about", "above", "across", "after", "against", "along", "although", "around", "as", "basically", "before",
        "behind", "below", "beside", "beyond", "by", "despite", "down", "except", "in", "inside", "is", "like", "near",
        "off", "on", "out", "outside", "over", "past", "so", "that", "though", "through", "under", "until", "up",
        "which", "while", "within", "without",
    ]

    public static func ending(of text: String) -> CallEnding {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var end = trimmed.endIndex
        while end > trimmed.startIndex {
            let index = trimmed.index(before: end)
            let character = trimmed[index]
            guard character.isWhitespace || closing.contains(character) else { break }
            end = index
        }
        let core = trimmed[..<end]
        guard let last = core.last else { return .unclear }
        if last == "…" || (last == "." && core.reversed().prefix(while: { $0 == "." }).count > 1) {
            return .unfinished
        }
        if ",:;-—".contains(last) { return .unfinished }
        let isClosed = "?!.".contains(last)
        if let word = lastWord(in: core) {
            if openWords.contains(word) { return .unfinished }
            if oftenOpenWords.contains(word), !"?!".contains(last) { return last == "." ? .unclear : .unfinished }
        }
        return isClosed ? .finished : .unclear
    }

    private static func lastWord(in text: Substring) -> String? {
        guard let token = text.split(whereSeparator: \.isWhitespace).last else { return nil }
        let word = String(token).trimmingCharacters(in: punctuation).lowercased()
            .replacingOccurrences(of: "’", with: "'")
        return word.isEmpty ? nil : word
    }
}

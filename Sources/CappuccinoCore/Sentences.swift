import Foundation


public enum Sentences {
    /// Caramel-2 garbles or drops a line this short on its own, so it is joined to the next one.
    static let shortestLine = 3

    /// Splits at `.`, `!` or `?` before a space, and at line breaks. An ellipsis is a pause, not an end.
    public static func split(_ text: String) -> [String] {
        var sentences: [String] = []
        var current = ""
        func flush() {
            let sentence = current.trimmingCharacters(in: .whitespaces)
            current = ""
            guard !sentence.isEmpty else { return }
            if let last = sentences.last, last.split(separator: " ").count < shortestLine {
                sentences[sentences.count - 1] = "\(last) \(sentence)"
            } else {
                sentences.append(sentence)
            }
        }
        for character in text {
            if character.isNewline {
                flush()
            } else if character.isWhitespace {
                if endsSentence(current) { flush() } else if !current.hasSuffix(" ") { current.append(" ") }
            } else {
                current.append(character)
            }
        }
        flush()
        return sentences
    }

    private static func endsSentence(_ text: String) -> Bool {
        let core = text.reversed().drop { "\"”’)]".contains($0) }
        guard let last = core.first else { return false }
        if last == "." { return core.dropFirst().first != "." }
        return last == "!" || last == "?"
    }
}

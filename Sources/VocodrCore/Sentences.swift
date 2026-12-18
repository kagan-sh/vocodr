import Foundation

public enum Sentences {
    /// Caramel-2 garbles or drops a line this short on its own, so it is joined to the next one.
    static let shortestLine = 3
    /// A say that is one line with this few spoken words is padded: alone, it slips about twice as often.
    static let shortestAlone = 4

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
        if sentences.count == 1, let only = sentences.first,
            (1..<shortestAlone).contains(SpokenText.from(only).split(separator: " ").count)
        {
            sentences[0] = padded(only)
        }
        return sentences
    }

    // "Done." → "Okay, done." Kept: "I", acronyms, and a line that already starts with okay.
    private static func padded(_ line: String) -> String {
        guard !line.lowercased().hasPrefix("okay"), !line.hasPrefix("OK") else { return line }
        let word = line.prefix(while: \.isLetter)
        let keepsCase = word == "I" || (word.count > 1 && word.allSatisfy(\.isUppercase))
        let first = String(line.prefix(1))
        return "Okay, \(keepsCase ? first : first.lowercased())\(line.dropFirst())"
    }

    private static func endsSentence(_ text: String) -> Bool {
        let core = text.reversed().drop { "\"”’)]".contains($0) }
        guard let last = core.first else { return false }
        if last == "." { return core.dropFirst().first != "." }
        return last == "!" || last == "?"
    }
}

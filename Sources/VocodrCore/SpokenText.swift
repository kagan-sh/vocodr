import Foundation
import Synchronization

/// Rewrites what a voice cannot read well into plain words: markup, symbols, links, paths, numbers,
/// acronyms and code names. "PR 314 changed `src/main.rs` → done ✅" becomes
/// "Pull request three hundred fourteen changed main dot R.S., done".
public enum SpokenText {
    public static func from(_ text: String) -> String {
        let spoken = rules.reduce(text) { $1.apply(to: $0) }
        guard text.first(where: \.isLetter)?.isUppercase == true, let first = spoken.first, first.isLowercase else {
            return spoken
        }
        return first.uppercased() + spoken.dropFirst()
    }

    // In order: what can't be spoken goes first, so later rules never see it.
    private static let rules = [
        Rule(#"https?://\S*[^\s.,;:!?)\]>]|www\.\S*[^\s.,;:!?)\]>]"#) { _ in "a link" },
        Rule(#"\*\*|__|`|^\s*(?:#{1,6}|>|[-*+•]|\d+[.)])\s+"#) { _ in "" },
        Rule(#"(?<![\w/])(?:~|\.\.?)?/(?:[\w.-]+/)*([\w.-]+)"#) { $0[1] },
        Rule(#"(?<![\w/])(?:[\w.-]+/)+([\w-]+\.[A-Za-z]{1,5})\b"#) { $0[1] },
        Rule(#"\b(?=[0-9a-f]*\d)(?=[0-9a-f]*[a-f])[0-9a-f]{7,}(?:-[0-9a-f]{4,})*\b"#) { _ in "" },
        Rule(#"\b(?:[A-Za-z]+_)*(?=[A-Za-z0-9]*\d)(?=[A-Za-z0-9]*[A-Za-z])[A-Za-z0-9]{16,}\b"#) { _ in "" },
        Rule(#"[\p{Extended_Pictographic}\p{Emoji_Modifier}\p{Regional_Indicator}\x{FE0F}\x{200D}\x{20E3}]"#) { _ in ""
        },
        Rule(#"\s*(?:[→←↔⇒⇐—–]|->|=>|<-|(?<=\s)--?(?=\s))\s*"#) { _ in ", " },
        Rule(#"[≥≤~|*]"#) { _ in "" },
        Rule(#"\b([Ee])nv var(s?)\b"#) { "\($0[1])nvironment variable\($0[2])" },
        Rule(#"\bPR(s?)\b"#) { "pull request\($0[1])" },
        Rule(#"\b([Rr])epo(s?)\b"#) { "\($0[1])epositor\($0[2].isEmpty ? "y" : "ies")" },
        Rule(#"\b([Vv])ocodr\b"#) { "\($0[1])ocoder" },
        Rule(#"\b(TODO|FIXME|OK|NOT|ALL|AND|THE|NEW|NOW|YES|NO|DONE|NOTE|STOP)\b"#) {
            plainWords[$0[1], default: $0[1]]
        },
        Rule(#"\b[A-Za-z]*(?:[a-z][A-Z]|[A-Z]{2}[a-z]{2})[A-Za-z]*\b"#) { split(camel: $0[0]) },
        Rule(#"(\b[Vv]ersion\s+)?\bv(\d+(?:\.\d+)*)\b"#) { version($0[1], $0[2]) },
        Rule(#"(\b[Vv]ersion\s+)?\b(\d+(?:\.\d+){2,})\b"#) { version($0[1], $0[2]) },
        Rule(#"\b(\d+(?:\.\d+)?)\s?(ms|s|KB|MB|GB)\b"#) { "\($0[1]) \(unitName($0[2], one: $0[1] == "1"))" },
        Rule(#"#(\d+)\b"#) { "number \($0[1])" },
        Rule(#"\b([A-Za-z][\w-]*)\.([A-Za-z]{1,5})\b"#) { "\($0[1]) dot \(fileExtension($0[2]))" },
        Rule(#"\b\d{1,3}(?:,\d{3})+\b"#) { $0[0].replacing(",", with: "") },
        Rule(#"\b(\d+)\.(\d+)\b"#) {
            "\(number($0[1])) point \($0[2].map { number(String($0)) }.joined(separator: " "))"
        },
        Rule(#"\b\d+\b"#) { number($0[0]) },
        Rule(#"\b([A-Z]{2,4})(s?)\b"#) { letters($0[1]) + $0[2] },
        Rule(#"([A-Z])\.\.(?!\.)"#) { "\($0[1])." },
        Rule(#"(\w)_(?=\w)"#) { "\($0[1]) " },
        Rule(#"(\w)/(?=\w)"#) { "\($0[1]) slash " },
        Rule(#"\s*%"#) { _ in " percent" },
        Rule(#"\s*&\s*"#) { _ in " and " },
        Rule(#"\s+"#) { _ in " " },
        Rule(#"\s+([,.!?;:])"#) { $0[1] },
        Rule(#",(?:\s*,)+"#) { _ in "," },
        Rule(#",([.!?])"#) { $0[1] },
        Rule(#"^[\s,]+|[\s,]+$"#) { _ in "" },
    ]

    private static let camelBreaks = [
        Rule(#"([a-z\d])([A-Z])"#) { "\($0[1]) \($0[2])" },
        Rule(#"([A-Z])([A-Z][a-z]{2})"#) { "\($0[1]) \($0[2])" },
    ]

    // Capital words that are words, not acronyms: said, not spelled.
    private static let plainWords = [
        "TODO": "to do", "FIXME": "fix me", "OK": "okay", "NOT": "not", "ALL": "all", "AND": "and",
        "THE": "the", "NEW": "new", "NOW": "now", "YES": "yes", "NO": "no", "DONE": "done", "NOTE": "note",
        "STOP": "stop",
    ]

    private static func version(_ said: String, _ dotted: String) -> String {
        let parts = dotted.split(separator: ".").map { number(String($0)) }
        return (said.isEmpty ? "version " : said) + parts.joined(separator: " point ")
    }

    private static func unitName(_ unit: String, one: Bool) -> String {
        let name =
            switch unit {
            case "ms": "millisecond"
            case "s": "second"
            case "KB": "kilobyte"
            case "MB": "megabyte"
            default: "gigabyte"
            }
        return one ? name : name + "s"
    }

    // "parseConfig" → "parse config", "JSONDecoder" → "JSON decoder", "SwiftUI" → "Swift UI".
    private static func split(camel: String) -> String {
        let parts = camelBreaks.reduce(camel) { $1.apply(to: $0) }.split(separator: " ")
        return parts.enumerated().map { index, part in
            index > 0 && part.dropFirst().allSatisfy(\.isLowercase) ? part.lowercased() : String(part)
        }.joined(separator: " ")
    }

    private static func fileExtension(_ name: String) -> String {
        name.lowercased().contains(where: { "aeiouy".contains($0) }) ? name : letters(name)
    }

    private static func letters(_ word: String) -> String {
        word.uppercased().map { "\($0)." }.joined()
    }

    private static let speller = Mutex(
        {
            let formatter = NumberFormatter()
            formatter.locale = Locale(identifier: "en_US")
            formatter.numberStyle = .spellOut
            return formatter
        }())

    private static func number(_ digits: String) -> String {
        speller.withLock { formatter in
            guard let value = Decimal(string: digits, locale: formatter.locale) else { return digits }
            return formatter.string(from: value as NSDecimalNumber) ?? digits
        }
    }
}

// A pattern compiled once and what each match is said as; `groups[0]` is the whole match and a
// group that did not take part is "".
private struct Rule: Sendable {
    let regex: NSRegularExpression
    let spoken: @Sendable (_ groups: [String]) -> String

    init(_ pattern: String, _ spoken: @escaping @Sendable (_ groups: [String]) -> String) {
        // every pattern is a literal, and the tests compile them all
        // swift-format-ignore: NeverUseForceTry
        regex = try! NSRegularExpression(pattern: pattern)
        self.spoken = spoken
    }

    func apply(to text: String) -> String {
        let source = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: source.length))
        guard !matches.isEmpty else { return text }
        let result = NSMutableString(string: source)
        for match in matches.reversed() {
            let groups = (0..<match.numberOfRanges).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? "" : source.substring(with: range)
            }
            result.replaceCharacters(in: match.range, with: spoken(groups))
        }
        return result as String
    }
}

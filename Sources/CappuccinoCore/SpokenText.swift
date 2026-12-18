import Foundation
import Synchronization

/// Rewrites what a voice cannot read well into plain words: numbers, acronyms,
/// file extensions and code symbols. "PR 314 changed main.rs" becomes
/// "P R three hundred fourteen changed main dot R S".
public enum SpokenText {
    public static func from(_ text: String) -> String {
        var spoken = text
        spoken.replace(/#(\d+)\b/) { "number \($0.1)" }
        spoken.replace(/\b([A-Za-z][\w-]*)\.([A-Za-z]{1,5})\b/) { "\($0.1) dot \(fileExtension(String($0.2)))" }
        spoken.replace(/\b\d+(?:\.\d+){2,}\b/) { $0.output.split(separator: ".").map { number(String($0)) }.joined(separator: " dot ") }
        spoken.replace(/\b\d{1,3}(?:,\d{3})+\b/) { $0.output.replacing(",", with: "") }
        spoken.replace(/\b\d+(?:\.\d+)?\b/) { number(String($0.output)) }
        spoken.replace(/\b([A-Z]{2,4})(s?)\b/) { letters(String($0.1)) + $0.2 }
        spoken.replace(/([A-Z])\.\.(?!\.)/) { "\($0.1)." }
        spoken.replace(/(\w)_(?=\w)/) { "\($0.1) " }
        spoken.replace(/(\w)\/(?=\w)/) { "\($0.1) slash " }
        spoken.replace(/\s*%/) { _ in " percent" }
        spoken.replace(/\s*&\s*/) { _ in " and " }
        return spoken
    }

    private static func fileExtension(_ name: String) -> String {
        name.lowercased().contains(where: { "aeiou".contains($0) }) ? name : letters(name)
    }

    private static func letters(_ word: String) -> String {
        word.uppercased().map { "\($0)." }.joined()
    }

    private static let speller = Mutex({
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

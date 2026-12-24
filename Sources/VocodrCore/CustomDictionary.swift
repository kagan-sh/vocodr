import Foundation
import Synchronization

public struct DictionaryEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var aliases: [String]
    public var replacement: String

    public var id: String { replacement.lowercased() }

    public init(aliases: [String], replacement: String) {
        self.aliases = aliases
        self.replacement = replacement
    }
}

public enum DictionaryError: Error, Equatable, Sendable {
    case emptyAliases
    case emptyReplacement

    public var message: String {
        switch self {
        case .emptyAliases: "Provide at least one word or phrase to replace."
        case .emptyReplacement: "Provide a non-empty replacement."
        }
    }
}

public struct CustomDictionary: Codable, Equatable, Sendable {
    public private(set) var entries: [DictionaryEntry]

    public init(entries: [DictionaryEntry] = []) {
        self.entries = []
        for entry in entries {
            try? add(aliases: entry.aliases, replacement: entry.replacement)
        }
    }

    public static func parseAliases(_ raw: String) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for piece in raw.split(separator: ",") {
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }
        return result
    }

    public mutating func add(aliases rawAliases: [String], replacement rawReplacement: String) throws(DictionaryError) {
        let replacement = rawReplacement.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !replacement.isEmpty else { throw .emptyReplacement }

        let cleaned = Self.parseAliases(rawAliases.joined(separator: ","))
        guard !cleaned.isEmpty else { throw .emptyAliases }

        let newKeys = Set(cleaned.map { $0.lowercased() })
        let targetKey = replacement.lowercased()

        for index in entries.indices where entries[index].replacement.lowercased() != targetKey {
            entries[index].aliases.removeAll { newKeys.contains($0.lowercased()) }
        }
        entries.removeAll { $0.aliases.isEmpty }

        if let existingIndex = entries.firstIndex(where: { $0.replacement.lowercased() == targetKey }) {
            var merged = entries[existingIndex].aliases
            var existingKeys = Set(merged.map { $0.lowercased() })
            for alias in cleaned where existingKeys.insert(alias.lowercased()).inserted {
                merged.append(alias)
            }
            entries[existingIndex] = DictionaryEntry(aliases: merged, replacement: replacement)
        } else {
            entries.append(DictionaryEntry(aliases: cleaned, replacement: replacement))
        }
    }

    @discardableResult
    public mutating func remove(term rawTerm: String) -> Bool {
        let term = rawTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return false }
        let key = term.lowercased()

        if let entry = entries.firstIndex(where: { $0.replacement.lowercased() == key }) {
            entries.remove(at: entry)
            return true
        }
        guard let index = entries.firstIndex(where: { $0.aliases.contains { $0.lowercased() == key } }) else {
            return false
        }
        entries[index].aliases.removeAll { $0.lowercased() == key }
        if entries[index].aliases.isEmpty { entries.remove(at: index) }
        return true
    }

    public func apply(to text: String) -> String {
        guard !text.isEmpty, !entries.isEmpty else { return text }

        var lookup: [String: String] = [:]
        var aliases: [String] = []
        for entry in entries {
            for alias in entry.aliases {
                let key = alias.lowercased()
                if lookup[key] == nil {
                    lookup[key] = entry.replacement
                    aliases.append(alias)
                }
            }
        }
        guard !aliases.isEmpty else { return text }

        aliases.sort { $0.count > $1.count }
        let alternatives = aliases.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
        let pattern = #"(?<![\p{L}\p{N}_])(?:"# + alternatives + #")(?![\p{L}\p{N}_])"#
        guard let regex = Self.regex(for: pattern) else { return text }

        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }

        var output = ""
        var cursor = 0
        for match in matches {
            let range = match.range
            if range.location > cursor {
                output += nsText.substring(with: NSRange(location: cursor, length: range.location - cursor))
            }
            let matched = nsText.substring(with: range)
            output += lookup[matched.lowercased()] ?? matched
            cursor = range.location + range.length
        }
        if cursor < nsText.length {
            output += nsText.substring(from: cursor)
        }
        return output
    }

    private static let compiled = Mutex<(pattern: String, regex: NSRegularExpression?)?>(nil)

    private static func regex(for pattern: String) -> NSRegularExpression? {
        compiled.withLock { cache in
            if cache?.pattern != pattern {
                cache = (pattern, try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]))
            }
            return cache?.regex
        }
    }
}

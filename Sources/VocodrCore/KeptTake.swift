/// What the last take left, kept until the next take ends: its audio until it has text, then the text.
/// A failed transcription or paste so loses nothing, and Paste Last Dictation tries again.
public enum KeptTake: Equatable, Sendable {
    case audio([Float])
    case text(String)

    public enum Outcome: Sendable {
        case pasted
        case heardNothing
        case failed(any Error)
    }

    nonisolated(nonsending) public func paste(
        transcribe: ([Float]) async throws -> String?, paste: (String) async throws -> Void
    ) async -> (kept: KeptTake?, outcome: Outcome) {
        let text: String
        switch self {
        case .text(let kept):
            text = kept
        case .audio(let samples):
            do {
                guard let heard = try await transcribe(samples) else { return (nil, .heardNothing) }
                text = heard
            } catch {
                return (self, .failed(error))
            }
        }
        do {
            try await paste(text)
            return (.text(text), .pasted)
        } catch {
            return (.text(text), .failed(error))
        }
    }
}

extension KeptTake {
    private static let longestLabel = 48

    public var label: String {
        guard case .text(let text) = self else { return "Not transcribed yet" }
        let words = text.replacing(PasteText.voiceLine, with: "").split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return words.count > Self.longestLabel ? "\(words.prefix(Self.longestLabel - 1))…" : words
    }
}

public struct KeptTakes: Sendable {
    public struct Entry: Identifiable, Sendable {
        public let id: Int
        public fileprivate(set) var take: KeptTake
    }

    public static let most = 3

    public private(set) var entries: [Entry] = []
    private var added = 0

    public init() {}

    @discardableResult
    public mutating func add(_ take: KeptTake) -> Int {
        added += 1
        entries.insert(Entry(id: added, take: take), at: 0)
        entries = Array(entries.prefix(Self.most))
        return added
    }

    public mutating func update(_ id: Int, to take: KeptTake?) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        if let take { entries[index].take = take } else { entries.remove(at: index) }
    }
}

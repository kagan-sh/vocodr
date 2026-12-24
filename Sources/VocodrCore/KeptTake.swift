import Foundation

/// What the last take left: its audio and marks until it has a message, then the message.
/// A failed transcription or paste loses nothing, and Paste Last Dictation tries again.
public enum KeptTake: Equatable, Sendable {
    case audio([Float], marks: [Mark])
    case message(Message)

    public enum Outcome: Sendable {
        case pasted
        case heardNothing
        case failed(any Error)
    }

    nonisolated(nonsending) public func paste(
        transcribe: ([Float], [Mark]) async throws -> Message?,
        paste: (Message) async throws -> Void
    ) async -> (kept: KeptTake?, outcome: Outcome) {
        let message: Message
        switch self {
        case .message(let kept):
            message = kept
        case .audio(let samples, let marks):
            do {
                guard let composed = try await transcribe(samples, marks) else {
                    return (nil, .heardNothing)
                }
                message = composed
            } catch {
                return (self, .failed(error))
            }
        }
        do {
            try await paste(message)
            return (.message(message), .pasted)
        } catch {
            return (.message(message), .failed(error))
        }
    }
}

extension KeptTake {
    private static let longestLabel = 48

    public var photos: [URL] {
        switch self {
        case .audio(_, let marks): marks.map(\.photo)
        case .message(let message): message.photos
        }
    }

    public var label: String {
        guard case .message(let message) = self else { return "Not transcribed yet" }
        let words = message.text.replacingOccurrences(of: PasteText.voiceLine, with: "")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if !words.isEmpty {
            return words.count > Self.longestLabel ? "\(words.prefix(Self.longestLabel - 1))…" : words
        }
        return AnnotationText.photos(message.photos.count) ?? ""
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

    public var photos: Set<URL> {
        Set(entries.flatMap { $0.take.photos })
    }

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

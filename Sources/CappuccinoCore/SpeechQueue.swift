/// The lines waiting to be spoken. Text is split into sentences; each sentence is one line the
/// helper makes on its own, so the first one plays while the rest are still being made. A line is
/// turned into spoken words and sent when the one before it is made, so a long text costs nothing
/// up front. Line ids only grow, so audio that arrives for a stopped line is dropped.
public struct SpeechQueue: Sendable {
    public enum Effect: Equatable, Sendable {
        case make(line: Int, text: String)
        case cancel(through: Int)
        case flushPlayer
    }

    private struct Line {
        let id: Int
        let text: String
        var sent = false
        var made = false
        var unplayedChunks = 0
    }

    private var lines: [Line] = []
    private var lastID = 0
    private var helperReady = false

    public init() {}

    public var isSpeaking: Bool { !lines.isEmpty }

    /// Lines waiting behind the one being spoken.
    public var queued: Int { max(lines.count - 1, 0) }

    public mutating func enqueue(_ text: String) -> [Effect] {
        for sentence in Sentences.split(text) {
            lastID += 1
            lines.append(Line(id: lastID, text: sentence))
        }
        return sendWaiting()
    }

    public mutating func helperBecameReady() -> [Effect] {
        helperReady = true
        return sendWaiting()
    }

    /// The helper died: everything it was making is lost.
    public mutating func helperLost() -> [Effect] {
        helperReady = false
        return clear(cancelHelper: false)
    }

    /// Returns true when the chunk should be played.
    public mutating func received(chunkFor id: Int) -> Bool {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return false }
        lines[index].unplayedChunks += 1
        return true
    }

    public mutating func played(chunkFor id: Int) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        lines[index].unplayedChunks -= 1
        dropSpoken()
    }

    public mutating func finished(_ id: Int) -> [Effect] {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return [] }
        lines[index].made = true
        dropSpoken()
        return sendWaiting()
    }

    public mutating func stop() -> [Effect] {
        clear(cancelHelper: true)
    }

    private mutating func clear(cancelHelper: Bool) -> [Effect] {
        guard !lines.isEmpty else { return [] }
        let sent = lines.contains(where: \.sent)
        lines.removeAll()
        return cancelHelper && sent ? [.cancel(through: lastID), .flushPlayer] : [.flushPlayer]
    }

    /// Sends the next line once the helper has made the one before.
    private mutating func sendWaiting() -> [Effect] {
        guard helperReady, !lines.contains(where: { $0.sent && !$0.made }),
            let index = lines.firstIndex(where: { !$0.sent })
        else { return [] }
        lines[index].sent = true
        return [.make(line: lines[index].id, text: SpokenText.from(lines[index].text))]
    }

    private mutating func dropSpoken() {
        while let first = lines.first, first.made, first.unplayedChunks == 0 {
            lines.removeFirst()
        }
    }
}

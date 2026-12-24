/// The lines waiting to be spoken. Text is split into sentences; each sentence is a line the helper
/// makes on its own, so the first plays while the rest are made. A line is sent once the one before
/// it is made, so a long text costs nothing up front. Line ids only grow, so old audio is dropped.
public struct SpeechQueue: Sendable {
    public static let stallLimit: Duration = .seconds(10)

    public enum Effect: Equatable, Sendable {
        case make(line: Int, text: String, tone: Tone, speaker: String? = nil)
        case cancel(through: Int)
        case flushPlayer
        case restartHelper
    }

    private struct Line {
        var id: Int
        let utteranceID: Int
        let text: String
        let tone: Tone
        let identity: SpeakerIdentity
        var speaker: String?
        var sent = false
        var made = false
        var unplayedChunks = 0
    }

    private var lines: [Line] = []
    private var lastID = 0
    private var lastUtteranceID = 0
    private var helperReady = false
    private var held = false
    private var progressAt: ContinuousClock.Instant?
    private var longestChunk = Duration.zero
    private var helperAnswered = false

    public init() {}

    public var isSpeaking: Bool { !lines.isEmpty }

    /// Lines waiting behind the one being spoken.
    public var queued: Int { max(lines.count - 1, 0) }

    public var queuedUtterances: Int {
        var previous = lines.first?.utteranceID
        var count = 0
        for line in lines.dropFirst() where line.utteranceID != previous {
            count += 1
            previous = line.utteranceID
        }
        return count
    }

    public var speakingState: SpeakingState? {
        guard let first = lines.first else { return nil }
        return SpeakingState(speaker: first.identity, queued: queuedUtterances)
    }

    public mutating func enqueue(
        _ text: String,
        tone: Tone,
        identity: SpeakerIdentity = SpeakerIdentity(),
        speaker: String? = nil
    ) -> [Effect] {
        let sentences = Sentences.split(text)
        guard !sentences.isEmpty else { return [] }
        lastUtteranceID += 1
        let utteranceID = lastUtteranceID
        for sentence in sentences {
            lastID += 1
            lines.append(
                Line(
                    id: lastID, utteranceID: utteranceID, text: sentence, tone: tone,
                    identity: identity, speaker: speaker))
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

    /// The engine is replaced on purpose: sent lines are dropped, the rest wait for the new one.
    public mutating func helperReplaced() -> [Effect] {
        helperReady = false
        let sent = lines.contains(where: \.sent)
        lines.removeAll(where: \.sent)
        for index in lines.indices { lines[index].speaker = nil }
        progressAt = nil
        return sent ? [.flushPlayer] : []
    }

    /// Returns true when the chunk should be played. `duration` is how long it takes to play.
    public mutating func received(chunkFor id: Int, lasting duration: Duration) -> Bool {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return false }
        helperAnswered = true
        lines[index].unplayedChunks += 1
        longestChunk = max(longestChunk, duration)
        return true
    }

    public mutating func played(chunkFor id: Int) {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return }
        lines[index].unplayedChunks -= 1
        progressAt = nil
        dropSpoken()
    }

    public mutating func hold(_ held: Bool) {
        self.held = held
        progressAt = nil
    }

    /// Call each second: drops the sent lines after `stallLimit` with nothing played; all if the helper went quiet.
    public mutating func checkStall(at now: ContinuousClock.Instant, paused: Bool = false) -> [Effect] {
        guard isSpeaking, helperReady, !held, !paused else {
            progressAt = nil
            return []
        }
        guard let progressAt else {
            self.progressAt = now
            helperAnswered = false
            return []
        }
        guard now - progressAt >= Self.stallLimit + longestChunk else { return [] }
        let inHelper = lines.last(where: { $0.sent && !$0.made })?.id
        if inHelper != nil, !helperAnswered {
            helperReady = false
            return clear(cancelHelper: false) + [.restartHelper]
        }
        lines.removeAll(where: \.sent)
        self.progressAt = nil
        return (inHelper.map { [.cancel(through: $0)] } ?? []) + [.flushPlayer] + sendWaiting()
    }

    public mutating func finished(_ id: Int) -> [Effect] {
        guard let index = lines.firstIndex(where: { $0.id == id }) else { return [] }
        helperAnswered = true
        lines[index].made = true
        dropSpoken()
        return sendWaiting()
    }

    public mutating func stop() -> [Effect] {
        clear(cancelHelper: true)
    }

    public mutating func skipCurrent() -> [Effect] {
        guard let currentUtterance = lines.first?.utteranceID else { return [] }
        let cancelThrough = lines.last(where: \.sent)?.id
        lines.removeAll { $0.utteranceID == currentUtterance }
        for index in lines.indices where lines[index].sent {
            lastID += 1
            lines[index].id = lastID
            lines[index].sent = false
            lines[index].made = false
            lines[index].unplayedChunks = 0
        }
        progressAt = nil
        let cancel: [Effect] = cancelThrough.map { [.cancel(through: $0)] } ?? []
        return cancel + [.flushPlayer] + sendWaiting()
    }

    private mutating func clear(cancelHelper: Bool) -> [Effect] {
        guard !lines.isEmpty else { return [] }
        let sent = lines.contains(where: \.sent)
        lines.removeAll()
        progressAt = nil
        return cancelHelper && sent ? [.cancel(through: lastID), .flushPlayer] : [.flushPlayer]
    }

    // Sends the next line once the one before is made; skips one with nothing to say, such as a code fence.
    private mutating func sendWaiting() -> [Effect] {
        guard helperReady, !lines.contains(where: { $0.sent && !$0.made }) else { return [] }
        while let index = lines.firstIndex(where: { !$0.sent }) {
            lines[index].sent = true
            let spoken = SpokenText.from(lines[index].text)
            guard spoken.isEmpty else {
                return [
                    .make(
                        line: lines[index].id, text: spoken, tone: lines[index].tone,
                        speaker: lines[index].speaker)
                ]
            }
            lines[index].made = true
        }
        dropSpoken()
        return []
    }

    private mutating func dropSpoken() {
        let drop = lines.prefix { $0.made && $0.unplayedChunks == 0 }.count
        if drop > 0 { lines.removeFirst(drop) }
    }
}

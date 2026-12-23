public enum VoicePhase: Equatable, Sendable {
    case loading
    case ready
    case failed(String)
}

public struct StatusLine: Equatable, Hashable, Sendable {
    public enum Dot: Equatable, Hashable, Sendable {
        case ready
        case busy
    }

    public let text: String
    public let dot: Dot?

    public init(dictation: Status, voice: VoicePhase, notice: String?, isSpeaking: Bool, isMuted: Bool = false) {
        switch (dictation, voice) {
        case (.failed(let message), _): (text, dot) = (message, nil)
        case (.starting, _), (.recording, _): (text, dot) = ("Listening", .busy)
        case (.transcribing, _), (.sending, _): (text, dot) = (dictation.text, .busy)
        case (.notice(let message), _): (text, dot) = (message, .ready)
        case (.ready, _) where isMuted && !isSpeaking: (text, dot) = ("Muted", .ready)
        case (_, .failed(let reason)): (text, dot) = ("Voice: \(reason)", nil)
        case (.loading, _), (_, .loading): (text, dot) = ("Loading…", nil)
        case (.ready, .ready) where isSpeaking: (text, dot) = ("Speaking", .busy)
        case (.ready, .ready): (text, dot) = (notice ?? "Ready", .ready)
        }
    }
}

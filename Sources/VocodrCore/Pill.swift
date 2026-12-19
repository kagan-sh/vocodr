public enum OutputMode: Equatable, Sendable {
    case text
    case dub

    public var toggled: OutputMode {
        self == .text ? .dub : .text
    }
}

/// What the pill at the bottom of the screen shows. Listening wins over a voice notice, which wins over
/// speaking: the voice is held while the microphone records, so it is not speaking to the person then.
public enum Pill: Equatable, Sendable {
    case idle
    case listening(OutputMode)
    case working(OutputMode)
    case speaking
    case sending(Int)
    case message(String)

    public init(status: Status, isSpeaking: Bool, voiceNotice: String?, outputMode: OutputMode = .text) {
        switch status {
        case .starting, .recording: self = .listening(outputMode)
        case .transcribing: self = .working(outputMode)
        case .sending(let left): self = .sending(left)
        case .notice(let message): self = .message(message)
        case .loading, .ready, .failed:
            self = voiceNotice.map { .message($0) } ?? (isSpeaking ? .speaking : .idle)
        }
    }

    /// Esc is taken from other apps only while the pill offers it; while listening, with the talk key's modifiers too.
    public func escapeModifiers(talk: Shortcut) -> Set<ShortcutModifiers> {
        switch self {
        case .listening: [[], talk.modifiers]
        case .speaking, .sending: [[]]
        case .idle, .working, .message: []
        }
    }

    public func tabModifiers(talk: Shortcut) -> Set<ShortcutModifiers> {
        switch self {
        case .listening: talk.modifiers.contains(.command) ? [[]] : [[], talk.modifiers]
        case .idle, .working, .speaking, .sending, .message: []
        }
    }

    /// What VoiceOver says when the pill changes; nil when it goes away.
    public var announcement: String? {
        switch self {
        case .idle: nil
        case .listening(.text): "Listening"
        case .listening(.dub): "Listening, Dub mode"
        case .working(.text): "Transcribing"
        case .working(.dub): "Dubbing"
        case .speaking: "Speaking. Press Escape to stop."
        case .sending(let left): left == SendCountdown.seconds ? "Sending in \(left). Press Escape to stop." : "\(left)"
        case .message(let message): message
        }
    }
}

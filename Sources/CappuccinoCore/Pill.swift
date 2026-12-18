/// What the pill at the bottom of the screen shows. Listening wins over speaking: the voice is held
/// while the microphone records, so it is not speaking to the person then.
public enum Pill: Equatable, Sendable {
    case idle
    case listening
    case working
    case speaking
    case message(String)

    public init(status: Status, isSpeaking: Bool) {
        switch status {
        case .starting, .recording: self = .listening
        case .transcribing: self = .working
        case .notice(let message): self = .message(message)
        case .loading, .ready, .failed: self = isSpeaking ? .speaking : .idle
        }
    }

    /// Esc stops the voice. It is taken from other apps only while the pill offers it.
    public var takesEscape: Bool {
        self == .speaking
    }

    /// What VoiceOver says when the pill changes; nil when it goes away.
    public var announcement: String? {
        switch self {
        case .idle: nil
        case .listening: "Listening"
        case .working: "Transcribing"
        case .speaking: "Speaking. Press Escape to stop."
        case .message(let message): message
        }
    }
}

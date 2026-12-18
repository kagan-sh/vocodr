/// What the pill at the bottom of the screen shows. Listening wins over a voice notice, which wins over
/// speaking: the voice is held while the microphone records, so it is not speaking to the person then.
public enum Pill: Equatable, Sendable {
    case idle
    case listening
    case working
    case speaking
    case sending(Int)
    case message(String)

    public init(status: Status, isSpeaking: Bool, voiceNotice: String?) {
        switch status {
        case .starting, .recording: self = .listening
        case .transcribing: self = .working
        case .sending(let left): self = .sending(left)
        case .notice(let message): self = .message(message)
        case .loading, .ready, .failed:
            self = voiceNotice.map { .message($0) } ?? (isSpeaking ? .speaking : .idle)
        }
    }

    /// Esc stops the voice or the send. It is taken from other apps only while the pill offers it.
    public var takesEscape: Bool {
        switch self {
        case .speaking, .sending: true
        case .idle, .listening, .working, .message: false
        }
    }

    /// What VoiceOver says when the pill changes; nil when it goes away.
    public var announcement: String? {
        switch self {
        case .idle: nil
        case .listening: "Listening"
        case .working: "Transcribing"
        case .speaking: "Speaking. Press Escape to stop."
        case .sending(let left): left == SendCountdown.seconds ? "Sending in \(left). Press Escape to stop." : "\(left)"
        case .message(let message): message
        }
    }
}

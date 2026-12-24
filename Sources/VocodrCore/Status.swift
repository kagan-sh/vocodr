/// What dictation is doing.
public enum Status: Equatable, Sendable {
    case loading
    case ready
    /// The key is down and the microphone is opening; the first sound flips it to `recording`.
    case starting
    case recording
    case transcribing
    case sending(Int)
    case notice(String)
    case failed(String)

    public var text: String {
        switch self {
        case .loading: "Getting the speech model ready…"
        case .ready: "Ready"
        case .starting, .recording: "Listening…"
        case .transcribing: "Transcribing…"
        case .sending: "Sending…"
        case .notice(let message), .failed(let message): message
        }
    }

    public static func afterNotice(covering failure: String?, modelLoaded: Bool) -> Status {
        modelLoaded ? .ready : failure.map(Status.failed) ?? .loading
    }

    public func afterLoading(shortcutProblem: String?) -> Status {
        switch self {
        case .loading: .ready
        case .failed(let reason) where reason != shortcutProblem: .ready
        default: self
        }
    }

    /// The microphone is taken for a take: from the key press until its release.
    public var isListening: Bool {
        self == .starting || self == .recording
    }
}

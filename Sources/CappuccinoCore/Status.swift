/// What dictation is doing.
public enum Status: Equatable, Sendable {
    case loading
    case ready
    case recording
    case transcribing
    case notice(String)
    case failed(String)

    public var text: String {
        switch self {
        case .loading: "Getting the speech model ready…"
        case .ready: "Ready"
        case .recording: "Listening…"
        case .transcribing: "Transcribing…"
        case .notice(let message), .failed(let message): message
        }
    }
}

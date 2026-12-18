enum Status: Equatable {
    case loading
    case ready
    case recording
    case transcribing
    case notice(String)
    case failed(String)

    var text: String {
        switch self {
        case .loading: "Loading the speech model…"
        case .ready: "Ready"
        case .recording: "Listening…"
        case .transcribing: "Transcribing…"
        case .notice(let message), .failed(let message): message
        }
    }

    var showsOverlay: Bool {
        switch self {
        case .recording, .transcribing, .notice: true
        case .loading, .ready, .failed: false
        }
    }
}

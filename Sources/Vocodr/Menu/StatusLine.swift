import VocodrCore

/// The menu header's status: what Vocodr is doing now, and the colour of the dot beside it.
struct StatusLine: Equatable {
    enum Dot {
        case ready
        case busy
    }

    let text: String
    let dot: Dot?

    /// `notice` says why another voice than the pick speaks.
    init(dictation: Status, voice: Voice.Phase, notice: String?, isSpeaking: Bool) {
        switch (dictation, voice) {
        case (.failed(let message), _): (text, dot) = (message, nil)
        case (.starting, _), (.recording, _): (text, dot) = ("Listening", .busy)
        case (.transcribing, _), (.sending, _): (text, dot) = (dictation.text, .busy)
        case (.notice(let message), _): (text, dot) = (message, .ready)
        case (_, .failed(let reason)): (text, dot) = ("Voice: \(reason)", nil)
        case (.loading, _), (_, .loading): (text, dot) = ("Loading…", nil)
        case (.ready, .ready) where isSpeaking: (text, dot) = ("Speaking", .busy)
        case (.ready, .ready): (text, dot) = (notice ?? "Ready", .ready)
        }
    }
}

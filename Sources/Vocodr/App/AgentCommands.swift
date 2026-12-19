import VocodrCore

/// Answers the `vocodr` CLI.
@MainActor
struct AgentCommands {
    let voice: Voice
    let dictation: Dictation

    func respond(to request: Request) -> Response {
        switch request {
        case .say(let text, let tone):
            if case .failed(let reason) = voice.phase { return .refused(reason) }
            voice.say(text, tone: tone)
            return .done
        case .stop:
            voice.stop()
            return .done
        case .status:
            let state = dictation.status.isListening ? .listening : voice.state
            return .status(VoiceStatus(state: state, voice: voice.speaking?.id ?? "none", queued: voice.queued))
        }
    }
}

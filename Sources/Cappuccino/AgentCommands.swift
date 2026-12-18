import CappuccinoCore

/// Answers the `cappuccino` CLI.
@MainActor
struct AgentCommands {
    let voice: Voice
    let dictation: Dictation

    func respond(to request: Request) -> Response {
        switch request {
        case .say(let text):
            if case .failed(let reason) = voice.phase { return .refused(reason) }
            voice.say(text)
            return .done
        case .stop:
            voice.stop()
            return .done
        case .status:
            let state = dictation.status == .recording ? .listening : voice.state
            return .status(VoiceStatus(state: state, voice: voice.speaking?.id ?? "none", queued: voice.queued))
        }
    }
}

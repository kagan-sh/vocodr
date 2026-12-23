import Foundation
import VocodrCore

/// Answers the `vocodr` CLI.
@MainActor
struct AgentCommands {
    let voice: Voice
    let dictation: Dictation
    let callMode: CallModeController
    let preferences: Preferences

    func say(
        _ text: String,
        tone: Tone,
        from: String? = nil,
        color: HexColor? = nil,
        voice requestedVoice: String? = nil
    ) -> Response {
        if case .failed(let reason) = voice.phase { return .refused(reason) }
        let identity = SpeakerIdentity(from: from, color: color)
        if let notice = voice.say(text, tone: tone, identity: identity, requestedVoice: requestedVoice) {
            return .notice(notice)
        }
        return .done
    }

    func respond(to request: Request) async -> Response {
        switch request {
        case .say(let text, let tone, let from, let color, let requestedVoice):
            return say(text, tone: tone, from: from, color: color, voice: requestedVoice)
        case .export(let text, let tone, let path):
            do {
                let url = URL(filePath: path)
                try await voice.export(text, tone: tone, to: url)
                return .exported(url.path(percentEncoded: false))
            } catch {
                return .refused(error.localizedDescription)
            }
        case .stop:
            voice.stop()
            return .done
        case .status:
            let listening = dictation.status.isListening || (callMode.isListening && !voice.isSpeaking)
            let state = listening ? .listening : voice.state
            return .status(VoiceStatus(state: state, voice: voice.speaking?.id ?? "none", queued: voice.queued))
        case .dictList:
            return .dictionary(preferences.dictionary.entries)
        case .dictAdd(let aliases, let replacement):
            var dictionary = preferences.dictionary
            do {
                try dictionary.add(aliases: aliases, replacement: replacement)
            } catch {
                return .refused(error.message)
            }
            preferences.dictionary = dictionary
            return .done
        case .dictRemove(let term):
            var dictionary = preferences.dictionary
            guard dictionary.remove(term: term) else {
                return .refused("No dictionary entry matched '\(term)'.")
            }
            preferences.dictionary = dictionary
            return .done
        }
    }
}

/// What the last take left, kept until the next take ends: its audio until it has text, then the text.
/// A failed transcription or paste so loses nothing, and Paste Last Dictation tries again.
public enum KeptTake: Equatable, Sendable {
    case audio([Float])
    case text(String)

    public enum Outcome: Sendable {
        case pasted
        case heardNothing
        case failed(any Error)
    }

    nonisolated(nonsending) public func paste(
        transcribe: ([Float]) async throws -> String?, paste: (String) async throws -> Void
    ) async -> (kept: KeptTake?, outcome: Outcome) {
        let text: String
        switch self {
        case .text(let kept):
            text = kept
        case .audio(let samples):
            do {
                guard let heard = try await transcribe(samples) else { return (nil, .heardNothing) }
                text = heard
            } catch {
                return (self, .failed(error))
            }
        }
        do {
            try await paste(text)
            return (.text(text), .pasted)
        } catch {
            return (.text(text), .failed(error))
        }
    }
}

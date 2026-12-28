import Observation
import VocodrCore

/// The words heard so far while the person talks, for the pill. When new samples arrive it reads
/// the last few seconds again with the loaded hearing model: the pill shows only the newest words,
/// and the pasted text still comes from the whole take. One reading runs at a time, and the take's
/// final reading never waits behind one.
@MainActor
@Observable
final class LiveTranscript {
    private static let window = 8_000
    private static let pause: Duration = .milliseconds(700)

    private(set) var text = ""
    @ObservationIgnored private var task: Task<Void, Never>?

    func follow(
        _ microphone: Microphone, with transcriber: any Transcribing, dictionary: CustomDictionary = CustomDictionary()
    ) {
        task?.cancel()
        text = ""
        let initialCount = microphone.sink.count
        task = Task { [weak self] in
            var lastCount = initialCount
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pause)
                guard !Task.isCancelled else { break }
                let count = microphone.sink.count
                guard count != lastCount else { continue }
                lastCount = count
                guard
                    let transcript = try? await transcriber.transcribe(
                        microphone.sink.suffix(milliseconds: Self.window)),
                    !Task.isCancelled
                else { continue }
                self?.text = transcript.message(marks: [], dictionary: dictionary).text
            }
        }
    }

    /// Stops reading. Await the returned task before the take's final reading: it ends once a
    /// reading in flight has let go of the hearing model.
    @discardableResult
    func stop() -> Task<Void, Never>? {
        let task = task
        self.task = nil
        text = ""
        task?.cancel()
        return task
    }
}

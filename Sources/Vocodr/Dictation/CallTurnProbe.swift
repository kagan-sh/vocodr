import VocodrCore

@MainActor
final class CallTurnProbe {
    private let microphone: Microphone
    private var reading: Task<Void, Never>?
    private var probed = 0
    private var probes = 0
    private var heard: Transcript?

    init(microphone: Microphone) {
        self.microphone = microphone
    }

    func start(
        with transcriber: any Transcribing, dictionary: CustomDictionary,
        judge: @escaping @MainActor (CallEnding) -> Void
    ) {
        reading?.cancel()
        heard = nil
        let samples = microphone.sink.samples(from: probed)
        probed += samples.count
        probes += 1
        reading = Task {
            let transcript = try? await transcriber.transcribe(samples)
            guard !Task.isCancelled else { return }
            heard = transcript
            judge(CallTurnJudge.ending(of: transcript?.message(marks: [], dictionary: dictionary).text ?? ""))
        }
    }

    func takeTurn() -> (heard: Transcript?, samples: [Float], first: Int) {
        defer { reset() }
        let taken = microphone.sink.takeSamples(upTo: probed)
        return (probes == 1 ? heard : nil, taken.samples, taken.first)
    }

    func extendToEnd() {
        probed = microphone.sink.bufferedCount
        heard = nil
        probes = max(probes, 2)
    }

    func reset() {
        reading?.cancel()
        reading = nil
        probed = 0
        probes = 0
        heard = nil
    }
}

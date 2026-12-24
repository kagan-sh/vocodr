import VocodrCore

@MainActor
final class CallTurnProbe {
    private let microphone: Microphone
    private var reading: Task<Void, Never>?
    private var probed = 0
    private var probes = 0
    private var heard: String?

    init(microphone: Microphone) {
        self.microphone = microphone
    }

    func start(
        with transcriber: Transcriber, dictionary: CustomDictionary, judge: @escaping @MainActor (CallEnding) -> Void
    ) {
        reading?.cancel()
        heard = nil
        let samples = microphone.samples(from: probed)
        probed += samples.count
        probes += 1
        reading = Task {
            let text = try? await transcriber.transcribe(samples, dictionary: dictionary)
            guard !Task.isCancelled else { return }
            heard = text
            judge(CallTurnJudge.ending(of: text ?? ""))
        }
    }

    func takeTurn() -> (heard: String?, samples: [Float]) {
        defer { reset() }
        return (probes == 1 ? heard : nil, microphone.takeSamples(upTo: probed))
    }

    func reset() {
        reading?.cancel()
        reading = nil
        probed = 0
        probes = 0
        heard = nil
    }
}

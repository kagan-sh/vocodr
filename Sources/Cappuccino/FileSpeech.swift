import AVFoundation
import CappuccinoCore

/// Speaks text with a voice's engine into a WAV file instead of the speaker, and times it: the same
/// engine `cappuccino say` uses, so its words can be checked with `--transcribe`.
enum FileSpeech {
    struct Timing {
        let load: Duration
        let firstSound: Duration
        let audioSeconds: Double
        let making: Duration
    }

    @MainActor
    static func run(voice id: String, text: String, to url: URL) async throws -> Timing {
        let catalog = try ModelLibrary.bundledCatalog()
        guard let entry = catalog.entry(id), entry.kind == .voice else { throw FileModeError.unknown(id) }
        let engine = Voice.engine(for: entry)
        let clock = ContinuousClock()
        let started = clock.now
        var ready = started
        var first: ContinuousClock.Instant?
        var samples: [Float] = []
        var resumed = false
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            engine.start(
                onEvent: { event in
                    switch event {
                    case .ready:
                        ready = clock.now
                        engine.make(line: 1, text: SpokenText.from(text), steps: Preferences().voiceSteps)
                    case .audio(_, let chunk):
                        if first == nil { first = clock.now }
                        samples += chunk
                    case .finished:
                        guard !resumed else { return }
                        resumed = true
                        done.resume()
                    case .failed(_, let reason):
                        guard !resumed else { return }
                        resumed = true
                        done.resume(throwing: FileModeError.stopped(reason))
                    }
                },
                onExit: { reason in
                    guard !resumed else { return }
                    resumed = true
                    done.resume(throwing: FileModeError.stopped(reason))
                }
            )
        }
        let finished = clock.now
        engine.shutDown()
        let format = AVAudioFormat(standardFormatWithSampleRate: engine.sampleRate, channels: 1)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        return Timing(
            load: ready - started, firstSound: (first ?? finished) - ready,
            audioSeconds: Double(samples.count) / engine.sampleRate, making: finished - ready
        )
    }
}

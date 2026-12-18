import AVFoundation
import VocodrCore

/// Speaks text with a voice's engine into a WAV file instead of the speaker, and times it: the same
/// engine and line queue `vocodr say` uses, so its words can be checked with `--transcribe`.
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
        let engine = Voice.engine(for: entry, in: catalog)
        let clock = ContinuousClock()
        let started = clock.now
        var ready = started
        var first: ContinuousClock.Instant?
        var samples: [Float] = []
        var queue = SpeechQueue()
        let steps = Preferences().voiceSteps
        _ = queue.enqueue(text, tone: .normal)
        var resumed = false
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            @MainActor func make(_ effects: [SpeechQueue.Effect]) {
                for case .make(let line, let text, let tone) in effects {
                    engine.make(line: line, text: text, steps: steps, tone: tone)
                }
                guard !queue.isSpeaking, !resumed else { return }
                resumed = true
                done.resume()
            }
            engine.start(
                onEvent: { event in
                    switch event {
                    case .ready:
                        ready = clock.now
                        make(queue.helperBecameReady())
                    case .audio(let line, let chunk):
                        guard queue.received(chunkFor: line, lasting: .zero) else { return }
                        if first == nil { first = clock.now }
                        samples += chunk
                        queue.played(chunkFor: line)
                    case .finished(let line):
                        make(queue.finished(line))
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
        guard let format = AVAudioFormat(standardFormatWithSampleRate: engine.sampleRate, channels: 1),
            let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = buffer.floatChannelData?[0]
        else { throw FileModeError.stopped("no audio buffer for \(samples.count) samples") }
        buffer.frameLength = buffer.frameCapacity
        channel.update(from: samples, count: samples.count)
        try AVAudioFile(forWriting: url, settings: format.settings).write(from: buffer)
        return Timing(
            load: ready - started, firstSound: (first ?? finished) - ready,
            audioSeconds: Double(samples.count) / engine.sampleRate, making: finished - ready
        )
    }
}

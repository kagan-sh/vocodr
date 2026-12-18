import AVFoundation
import FluidAudio

enum RecorderError: Error {
    case noMicrophone
}

/// A fresh engine per take, so a newly picked microphone always brings its own format.
@MainActor
enum MicrophoneEngine {
    static func start(on device: AudioDeviceID?, tap: @escaping AVAudioNodeTapBlock) throws -> AVAudioEngine {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        if let device {
            try input.auAudioUnit.setDeviceID(device)
            // Without this, start() quietly goes back to the default microphone (macOS 27).
            engine.prepare()
        }
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: Recorder.bufferSize, format: format, block: tap)
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        return engine
    }

    static func stop(_ engine: AVAudioEngine) {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}

@MainActor
final class Recorder {
    nonisolated static let bufferSize: AVAudioFrameCount = 4096

    let meter = LevelMeter()
    private var engine: AVAudioEngine?
    private let sink = SampleSink()

    func start(on device: AudioDeviceID?) throws {
        sink.reset()
        meter.reset()
        engine = try MicrophoneEngine.start(on: device, tap: Self.tapBlock(into: sink) { [meter] levels in
            Task { @MainActor in meter.push(levels) }
        })
    }

    func stop() -> [Float] {
        if let engine { MicrophoneEngine.stop(engine) }
        engine = nil
        return sink.drain()
    }

    /// The last `seconds` heard so far, at the hearing model's rate.
    func recent(seconds: Int) -> [Float] {
        sink.suffix(seconds * ASRConstants.sampleRate)
    }

    // Built outside the main actor: the tap runs on an audio thread.
    private nonisolated static func tapBlock(
        into sink: SampleSink, levels: @escaping @Sendable ([Float]) -> Void
    ) -> AVAudioNodeTapBlock {
        { buffer, _ in
            sink.append(buffer)
            levels(Loudness.levels(of: buffer, parts: 4))
        }
    }
}

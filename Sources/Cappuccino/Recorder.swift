import AVFoundation

enum RecorderError: Error {
    case noMicrophone
}

@MainActor
final class Recorder {
    nonisolated static let bufferSize: AVAudioFrameCount = 4096

    private let engine = AVAudioEngine()
    private let sink = SampleSink()

    func start() throws {
        let input = engine.inputNode
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noMicrophone }
        sink.reset()
        input.installTap(onBus: 0, bufferSize: Self.bufferSize, format: format, block: Self.tapBlock(into: sink))
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
    }

    func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        return sink.drain()
    }

    // Built outside the main actor: the tap runs on an audio thread.
    private nonisolated static func tapBlock(into sink: SampleSink) -> AVAudioNodeTapBlock {
        { buffer, _ in sink.append(buffer) }
    }
}

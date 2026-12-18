import AVFoundation

/// Plays the helper's 48 kHz mono audio. The engine stays running between lines, so the
/// output device stays open and a stop is instant.
@MainActor
final class SpeechPlayer {
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let format: AVAudioFormat
    private var held = false
    private var observer: (any NSObjectProtocol)?

    /// `onInterrupted` runs when the output device changes; whatever was scheduled is gone.
    init(onInterrupted: @escaping @MainActor () -> Void) {
        format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { _ in
            MainActor.assumeIsolated { onInterrupted() }
        }
    }

    func play(_ samples: [Float], onPlayed: @escaping @Sendable () -> Void) throws {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = buffer.floatChannelData?[0]
        else { return }
        buffer.frameLength = buffer.frameCapacity
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        if !engine.isRunning { try engine.start() }
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { _ in onPlayed() }
        if !held, !node.isPlaying { node.play() }
    }

    func flush() {
        node.stop()
    }

    /// Holds playback while the microphone records, so the voice is not dictated back.
    func setHeld(_ held: Bool) {
        self.held = held
        if held {
            node.pause()
        } else if engine.isRunning {
            node.play()
        }
    }
}

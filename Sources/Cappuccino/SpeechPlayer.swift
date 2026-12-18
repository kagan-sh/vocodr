import AVFoundation
import OSLog
import Synchronization

/// Plays a voice's mono audio at that voice's sample rate. The engine stays running between lines, so the
/// output device stays open and a stop is instant.
@MainActor
final class SpeechPlayer {
    /// What the speaker plays, for the pill's wave.
    let meter = LevelMeter()
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var format: AVAudioFormat
    private var held = false
    private var device: AudioDeviceID?
    private var observer: (any NSObjectProtocol)?

    /// `onInterrupted` runs when the output device changes; whatever was scheduled is gone.
    init(onInterrupted: @escaping @MainActor () -> Void) {
        format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        tapOutput()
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

    /// Moves playback to another speaker. Whatever was scheduled is dropped.
    func route(to device: AudioDeviceID) {
        guard device != self.device else { return }
        node.stop()
        engine.stop()
        do {
            try engine.outputNode.auAudioUnit.setDeviceID(device)
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
            tapOutput()
            self.device = device
        } catch {
            Logger(subsystem: "sh.kagan.cappuccino", category: "voice").error("speaker \(device) refused: \(error)")
        }
    }

    /// Each voice makes audio at its own rate; whatever was scheduled at the old rate is dropped.
    func use(sampleRate: Double) {
        guard sampleRate != format.sampleRate,
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        else { return }
        node.stop()
        engine.disconnectNodeOutput(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.format = format
    }

    func flush() {
        node.stop()
    }

    private func tapOutput() {
        let mixer = engine.mainMixerNode
        mixer.removeTap(onBus: 0)
        mixer.installTap(onBus: 0, bufferSize: 2048, format: nil, block: Self.levelTap { [meter] levels in
            Task { @MainActor in meter.push(levels) }
        })
    }

    // Built outside the main actor: the tap runs on an audio thread. The mixer keeps running between
    // lines, so a silence after silence is not reported.
    private nonisolated static func levelTap(_ report: @escaping @Sendable ([Float]) -> Void) -> AVAudioNodeTapBlock {
        let wasSilent = Mutex(false)
        return { buffer, _ in
            let levels = Loudness.levels(of: buffer, parts: 2)
            let silent = levels.allSatisfy { $0 == 0 }
            guard !(silent && wasSilent.withLock { $0 }) else { return }
            wasSilent.withLock { $0 = silent }
            report(levels)
        }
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

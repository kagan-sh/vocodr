import AVFoundation
import FluidAudio
import Synchronization

/// Collects 16 kHz mono samples on the audio tap's thread, away from the main actor.
final class SampleSink: Sendable {
    private let converter = AudioConverter()
    private let samples = Mutex<[Float]>([])

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let chunk = try? converter.resampleBuffer(buffer) else { return }
        samples.withLock { $0.append(contentsOf: chunk) }
    }

    func reset() {
        samples.withLock { $0.removeAll() }
    }

    /// The last `seconds` heard so far, at the hearing model's rate.
    func suffix(seconds: Int) -> [Float] {
        samples.withLock { Array($0.suffix(seconds * ASRConstants.sampleRate)) }
    }

    func drain() -> [Float] {
        samples.withLock { samples in
            defer { samples.removeAll() }
            return samples
        }
    }
}

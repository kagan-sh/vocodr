import AVFoundation
import FluidAudio
import Synchronization
import VocodrCore

/// Collects 16 kHz mono samples on the audio tap's thread, away from the main actor.
final class SampleSink: Sendable {
    private let converter = AudioConverter()
    private let samples = Mutex<[Float]>([])
    private let limit: TakeLimit?

    init(limit: TakeLimit? = nil) {
        self.limit = limit
    }

    @discardableResult
    func append(_ buffer: AVAudioPCMBuffer) -> Bool {
        if let limit, samples.withLock({ limit.isFull(count: $0.count) }) { return false }
        guard let chunk = try? converter.resampleBuffer(buffer), !chunk.isEmpty else { return false }
        return samples.withLock { samples in
            let allowed = limit?.allowed(existing: samples.count, arriving: chunk.count) ?? chunk.count
            if allowed > 0 { samples.append(contentsOf: chunk.prefix(allowed)) }
            guard let limit else { return false }
            return limit.isFull(count: samples.count)
        }
    }

    func reset() {
        samples.withLock { $0.removeAll() }
    }

    var count: Int {
        samples.withLock { $0.count }
    }

    /// The last `seconds` heard so far, at the hearing model's rate.
    func suffix(seconds: Int) -> [Float] {
        samples.withLock { Array($0.suffix(seconds * ASRConstants.sampleRate)) }
    }

    func suffix(milliseconds: Int) -> [Float] {
        let count = max((milliseconds * ASRConstants.sampleRate) / 1000, 1)
        return samples.withLock { Array($0.suffix(count)) }
    }

    func trim(keepingSeconds: Int) {
        trim(keepingMilliseconds: keepingSeconds * 1000)
    }

    func trim(keepingMilliseconds: Int) {
        let keep = max((keepingMilliseconds * ASRConstants.sampleRate) / 1000, 0)
        samples.withLock { samples in
            if samples.count > keep {
                samples.removeFirst(samples.count - keep)
            }
        }
    }

    func drain() -> [Float] {
        samples.withLock { samples in
            defer { samples.removeAll() }
            return samples
        }
    }
}

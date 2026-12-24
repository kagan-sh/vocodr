import AVFoundation
import FluidAudio
import Synchronization
import VocodrCore

/// Collects 16 kHz mono samples on the audio tap's thread, away from the main actor.
final class SampleSink: Sendable {
    private struct State {
        var samples: [Float] = []
        var limit: TakeLimit?
        var reportedLimit = false
    }

    private let converter = AudioConverter()
    private let state = Mutex(State())

    init(limit: TakeLimit? = nil) {
        state.withLock { $0.limit = limit }
    }

    @discardableResult
    func append(_ buffer: AVAudioPCMBuffer) -> Bool {
        let isFull = state.withLock { state in
            guard let limit = state.limit else { return false }
            return limit.isFull(count: state.samples.count)
        }
        if isFull { return false }
        guard let chunk = try? converter.resampleBuffer(buffer), !chunk.isEmpty else { return false }
        return state.withLock { state in
            guard let limit = state.limit else {
                state.samples.append(contentsOf: chunk)
                return false
            }
            let allowed = limit.allowed(existing: state.samples.count, arriving: chunk.count)
            if allowed > 0 { state.samples.append(contentsOf: chunk.prefix(allowed)) }
            guard limit.isFull(count: state.samples.count), !state.reportedLimit else { return false }
            state.reportedLimit = true
            return true
        }
    }

    func reset(limit: TakeLimit? = nil) {
        state.withLock { state in
            state.samples.removeAll()
            state.limit = limit
            state.reportedLimit = false
        }
    }

    var count: Int {
        state.withLock { $0.samples.count }
    }

    /// The last `seconds` heard so far, at the hearing model's rate.
    func suffix(seconds: Int) -> [Float] {
        state.withLock { Array($0.samples.suffix(seconds * ASRConstants.sampleRate)) }
    }

    func suffix(milliseconds: Int) -> [Float] {
        let count = max((milliseconds * ASRConstants.sampleRate) / 1000, 1)
        return state.withLock { Array($0.samples.suffix(count)) }
    }

    func trim(keepingSeconds: Int) {
        trim(keepingMilliseconds: keepingSeconds * 1000)
    }

    func trim(keepingMilliseconds: Int) {
        let keep = max((keepingMilliseconds * ASRConstants.sampleRate) / 1000, 0)
        state.withLock { state in
            if state.samples.count > keep {
                state.samples.removeFirst(state.samples.count - keep)
            }
        }
    }

    func samples(from index: Int) -> [Float] {
        state.withLock { Array($0.samples.dropFirst(index)) }
    }

    func takeSamples(upTo index: Int) -> [Float] {
        state.withLock { state in
            defer { state.samples.removeFirst(min(index, state.samples.count)) }
            return Array(state.samples.prefix(index))
        }
    }

    func drain() -> [Float] {
        state.withLock { state in
            defer {
                state.samples.removeAll()
                state.reportedLimit = false
            }
            return state.samples
        }
    }
}

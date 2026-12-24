import AVFoundation
import FluidAudio
import Synchronization
import VocodrCore

/// Collects 16 kHz mono samples on the audio tap's thread, away from the main actor.
final class SampleSink: Sendable {
    private struct State {
        var samples: [Float] = []
        var clock = SampleClock()
        var limit: TakeLimit?
        var reportedLimit = false
    }

    private let converter = AudioConverter()
    private let state = Mutex(State())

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
                state.clock.append(chunk.count)
                return false
            }
            let allowed = limit.allowed(existing: state.samples.count, arriving: chunk.count)
            if allowed > 0 {
                state.samples.append(contentsOf: chunk.prefix(allowed))
                state.clock.append(allowed)
            }
            guard limit.isFull(count: state.samples.count), !state.reportedLimit else { return false }
            state.reportedLimit = true
            return true
        }
    }

    func reset(limit: TakeLimit? = nil) {
        state.withLock { state in
            state.samples.removeAll()
            state.clock.reset()
            state.limit = limit
            state.reportedLimit = false
        }
    }

    var count: Int { state.withLock { $0.clock.total } }
    var bufferedCount: Int { state.withLock { $0.samples.count } }

    /// The last `seconds` heard so far, at the hearing model's rate.
    func suffix(seconds: Int) -> [Float] {
        state.withLock { Array($0.samples.suffix(seconds * ASRConstants.sampleRate)) }
    }

    func suffix(milliseconds: Int) -> [Float] {
        let count = max((milliseconds * ASRConstants.sampleRate) / 1000, 1)
        return state.withLock { Array($0.samples.suffix(count)) }
    }

    func trim(keepingMilliseconds: Int) {
        let keep = max((keepingMilliseconds * ASRConstants.sampleRate) / 1000, 0)
        state.withLock { state in
            if state.samples.count > keep {
                let removed = state.samples.count - keep
                state.samples.removeFirst(removed)
                state.clock.dropFirst(removed)
            }
        }
    }

    func samples(from index: Int) -> [Float] {
        state.withLock { Array($0.samples.dropFirst(index)) }
    }

    func takeSamples(upTo index: Int) -> (samples: [Float], first: Int) {
        state.withLock { state in
            let first = state.clock.start
            let removed = min(index, state.samples.count)
            guard removed < state.samples.count else {
                defer {
                    state.samples.removeAll()
                    state.clock.dropFirst(removed)
                }
                return (state.samples, first)
            }
            defer {
                state.samples.removeFirst(removed)
                state.clock.dropFirst(removed)
            }
            return (Array(state.samples.prefix(index)), first)
        }
    }

    func drain() -> (samples: [Float], first: Int) {
        state.withLock { state in
            let first = state.clock.drain()
            defer {
                state.samples.removeAll()
                state.reportedLimit = false
            }
            return (state.samples, first)
        }
    }
}

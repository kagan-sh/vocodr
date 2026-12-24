import AVFoundation
import FluidAudio
import Synchronization
import VocodrCore

/// Where the microphone's buffers go: into the take while one is open, and as loudness to whoever
/// watches. Set from the main actor, read on the audio thread.
final class MicrophoneTap: Sendable {
    struct Take: Sendable {
        let heard: @Sendable () -> Void
        let levels: @Sendable ([Float]) -> Void
        let capped: @Sendable () -> Void
    }

    private struct Routes {
        var take: Take?
        var heardFirst = false
        var level: (@Sendable (Float) -> Void)?
        var pace = LevelPace()
    }

    let sink = SampleSink()
    private let routes = Mutex(Routes())

    func open(_ take: Take, capped: Bool = false) {
        sink.reset(limit: capped ? TakeLimit(sampleRate: ASRConstants.sampleRate) : nil)
        routes.withLock {
            $0.take = take
            $0.heardFirst = false
        }
    }

    /// Ends the take and returns all it heard.
    func close() -> (samples: [Float], first: Int) {
        routes.withLock { $0.take = nil }
        return sink.drain()
    }

    func watchLevel(_ level: (@Sendable (Float) -> Void)?) {
        routes.withLock { $0.level = level }
    }

    nonisolated var block: AVAudioNodeTapBlock {
        { [self] buffer, _ in deliver(buffer) }
    }

    private func deliver(_ buffer: AVAudioPCMBuffer) {
        let (take, first, due, level) = routes.withLock {
            routes -> (Take?, Bool, Bool, (@Sendable (Float) -> Void)?) in
            defer { if routes.take != nil { routes.heardFirst = true } }
            let take = routes.take
            let first = take != nil && !routes.heardFirst
            guard take != nil || routes.level != nil else { return (nil, false, false, nil) }
            let due = routes.pace.admit(at: .now)
            return (take, first, due, due ? routes.level : nil)
        }
        guard take != nil || level != nil else { return }
        if let take {
            let capped = sink.append(buffer)
            if first { take.heard() }
            if capped { take.capped() }
        }
        guard due else { return }
        let levels = Loudness.levels(of: buffer, parts: max(Int(buffer.frameLength) / 1024, 1))
        take?.levels(levels)
        level?(levels.max() ?? 0)
    }
}

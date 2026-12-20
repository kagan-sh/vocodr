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
    }

    let sink = SampleSink(limit: TakeLimit(sampleRate: ASRConstants.sampleRate))
    private let routes = Mutex(Routes())

    func open(_ take: Take) {
        sink.reset()
        routes.withLock {
            $0.take = take
            $0.heardFirst = false
        }
    }

    /// Ends the take and returns all it heard.
    func close() -> [Float] {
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
        let (take, first, level) = routes.withLock { routes in
            defer { if routes.take != nil { routes.heardFirst = true } }
            return (routes.take, routes.take != nil && !routes.heardFirst, routes.level)
        }
        guard take != nil || level != nil else { return }
        let levels = Loudness.levels(of: buffer, parts: max(Int(buffer.frameLength) / 1024, 1))
        if let take {
            let capped = sink.append(buffer)
            if first { take.heard() }
            take.levels(levels)
            if capped { take.capped() }
        }
        level?(levels.max() ?? 0)
    }
}

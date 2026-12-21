import AVFoundation
import Accelerate
import Observation

enum Loudness {
    /// One level per equal part of the buffer's first channel: its RMS from -60 dB (0) to 0 dB (1).
    nonisolated static func levels(of buffer: AVAudioPCMBuffer, parts: Int) -> [Float] {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return [] }
        let all = UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength))
        let size = max(all.count / parts, 1)
        return stride(from: 0, to: all.count, by: size).map { start in
            let rms = vDSP.rootMeanSquare(UnsafeBufferPointer(rebasing: all[start..<min(start + size, all.count)]))
            return min(max((20 * log10(max(rms, 1e-6)) + 60) / 60, 0), 1)
        }
    }
}

/// The last moments of loudness, newest last, for the pill's wave.
@MainActor
@Observable
final class LevelMeter {
    static let length = 24

    private(set) var levels = [Float](repeating: 0, count: length)

    func push(_ new: [Float]) {
        guard !new.isEmpty else { return }
        let take = min(new.count, Self.length)
        let keep = Self.length - take
        if keep > 0 {
            for index in 0..<keep {
                levels[index] = levels[index + take]
            }
        }
        let start = new.count - take
        for index in 0..<take {
            levels[keep + index] = new[start + index]
        }
    }

    func reset() {
        for index in levels.indices {
            levels[index] = 0
        }
    }
}

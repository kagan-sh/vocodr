import AVFoundation
import Testing
@testable import Vocodr

private func audioBuffer(_ samples: [Float], rate: Double) -> AVAudioPCMBuffer {
    let format = AVAudioFormat(
        commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(max(samples.count, 1)))!
    buffer.frameLength = AVAudioFrameCount(samples.count)
    if !samples.isEmpty {
        buffer.floatChannelData![0].update(from: samples, count: samples.count)
    }
    return buffer
}

struct SampleSinkTests {
    @Test func appendCountsSamplesAndTakesThemAllWhenAskedForEverything() {
        let sink = SampleSink()
        for value in 0..<3 {
            sink.append(audioBuffer([Float](repeating: Float(value), count: 100), rate: 16_000))
        }
        #expect(sink.count == 300)
        #expect(sink.bufferedCount == 300)

        let all = sink.takeSamples(upTo: 300)
        #expect(all.samples.count == 300)
        #expect(all.samples.first == 0)
        #expect(all.samples.last == 2)
        #expect(all.first == 0)
        #expect(sink.bufferedCount == 0)
        #expect(sink.count == 300)

        sink.append(audioBuffer([Float](repeating: 9, count: 100), rate: 16_000))
        #expect(sink.bufferedCount == 100)
        #expect(sink.count == 400)
    }

    @Test func takeSamplesKeepsTheTailAndClockWhenAskedForAPrefix() {
        let sink = SampleSink()
        sink.append(audioBuffer([Float](repeating: 1, count: 100), rate: 16_000))
        sink.append(audioBuffer([Float](repeating: 2, count: 100), rate: 16_000))
        let prefix = sink.takeSamples(upTo: 120)
        #expect(prefix.samples.count == 120)
        #expect(prefix.first == 0)
        #expect(sink.bufferedCount == 80)
        #expect(sink.count == 200)
        let rest = sink.takeSamples(upTo: 80)
        #expect(rest.samples.count == 80)
        #expect(rest.samples.allSatisfy { $0 == 2 })
        #expect(rest.first == 120)
        #expect(sink.bufferedCount == 0)
    }
}

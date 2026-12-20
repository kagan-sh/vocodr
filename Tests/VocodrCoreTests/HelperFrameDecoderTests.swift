import Foundation
import Synchronization
import Testing
import VocodrCore

struct HelperFrameDecoderTests {
    private func frame(_ line: UInt32, _ samples: [Float]) -> Data {
        var data = Data()
        withUnsafeBytes(of: line.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: Int32(samples.count).littleEndian) { data.append(contentsOf: $0) }
        for sample in samples {
            withUnsafeBytes(of: sample.bitPattern.littleEndian) { data.append(contentsOf: $0) }
        }
        return data
    }

    @Test func decodesEachKindOfFrame() {
        var decoder = HelperFrameDecoder()
        let events = decoder.decode(frame(0, []) + frame(3, [0.5, -0.25]) + frame(3, []))
        #expect(events == [.ready, .audio(line: 3, samples: [0.5, -0.25]), .finished(line: 3)])
    }

    @Test func waitsForTheRestOfASplitFrame() {
        var decoder = HelperFrameDecoder()
        let bytes = frame(7, [1, 2, 3]) + frame(7, [])
        var events: [HelperEvent] = []
        for byte in bytes {
            events += decoder.decode(Data([byte]))
        }
        #expect(events == [.audio(line: 7, samples: [1, 2, 3]), .finished(line: 7)])
    }

    @Test @MainActor func decodesFramesFromAnAsyncStream() async {
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        let received = Mutex<[HelperEvent]>([])
        let task = Task {
            await HelperFrameDecoder.events(from: stream) { event in
                received.withLock { $0.append(event) }
            }
        }
        continuation.yield(frame(0, []))
        continuation.yield(frame(3, [0.5, -0.25]) + frame(3, []))
        continuation.finish()
        await task.value
        #expect(
            received.withLock { $0 } == [.ready, .audio(line: 3, samples: [0.5, -0.25]), .finished(line: 3)])
    }
}

import Darwin
import Foundation
import Synchronization
import Testing
import VocodrCore

private struct ProbeSequence: AsyncSequence, Sendable {
    typealias Element = Data
    let frames: [Data]
    let onNext: @Sendable () -> Void

    struct Iterator: AsyncIteratorProtocol {
        var frames: [Data]
        var index = 0
        let onNext: @Sendable () -> Void

        nonisolated(nonsending) mutating func next() async -> Data? {
            onNext()
            guard index < frames.count else { return nil }
            defer { index += 1 }
            return frames[index]
        }
    }

    func makeAsyncIterator() -> Iterator {
        Iterator(frames: frames, onNext: onNext)
    }
}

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

    @Test @MainActor func decodingRunsOffTheMainActor() async {
        #expect(pthread_main_np() != 0)
        let onMain = Mutex<Bool?>(nil)
        let sequence = ProbeSequence(
            frames: [frame(0, []), frame(3, [0.5, -0.25]) + frame(3, [])]
        ) {
            let isMain = pthread_main_np() != 0
            onMain.withLock { value in
                if value == nil { value = isMain }
            }
        }
        let received = Mutex<[HelperEvent]>([])
        let deliveredOnMain = Mutex<Bool?>(nil)
        await HelperFrameDecoder.events(from: sequence) { event in
            let isMain = pthread_main_np() != 0
            deliveredOnMain.withLock { value in
                if value == nil { value = isMain }
            }
            received.withLock { $0.append(event) }
        }
        #expect(onMain.withLock { $0 } == false)
        #expect(deliveredOnMain.withLock { $0 } == true)
        #expect(
            received.withLock { $0 } == [.ready, .audio(line: 3, samples: [0.5, -0.25]), .finished(line: 3)])
    }
}

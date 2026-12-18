import CappuccinoCore
import Testing

struct SpeechQueueTests {
    private func readyQueue() -> SpeechQueue {
        var queue = SpeechQueue()
        _ = queue.helperBecameReady()
        return queue
    }

    @Test func sendsEachSentenceAsALine() {
        var queue = readyQueue()
        let result1 = queue.enqueue("I found it. I fixed it.")
        #expect(result1 == [.make(line: 1, text: "I found it."), .make(line: 2, text: "I fixed it.")])
        #expect(queue.isSpeaking)
        #expect(queue.queued == 1)
    }

    @Test func holdsLinesUntilTheHelperIsReady() {
        var queue = SpeechQueue()
        let result2 = queue.enqueue("Line one here. Line two here.")
        #expect(result2.isEmpty)
        #expect(queue.queued == 1)
        let result3 = queue.helperBecameReady()
        #expect(result3 == [.make(line: 1, text: "Line one here."), .make(line: 2, text: "Line two here.")])
        let result4 = queue.enqueue("Line three here.")
        #expect(result4 == [.make(line: 3, text: "Line three here.")])
    }

    @Test func aLineEndsWhenItIsMadeAndAllItsAudioHasPlayed() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here. Line two here.")
        let result5 = queue.received(chunkFor: 1)
        #expect(result5)
        let result6 = queue.received(chunkFor: 1)
        #expect(result6)
        queue.finished(1)
        queue.played(chunkFor: 1)
        #expect(queue.queued == 1)
        queue.played(chunkFor: 1)
        #expect(queue.queued == 0)
        #expect(queue.isSpeaking)
        let result7 = queue.received(chunkFor: 2)
        #expect(result7)
        queue.played(chunkFor: 2)
        queue.finished(2)
        #expect(!queue.isSpeaking)
    }

    @Test func stopCancelsTheHelperAndFlushesThePlayer() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here. Line two here. Line three here.")
        _ = queue.received(chunkFor: 1)
        let result8 = queue.stop()
        #expect(result8 == [.cancel(through: 3), .flushPlayer])
        #expect(!queue.isSpeaking)
        #expect(queue.queued == 0)
    }

    @Test func audioForAStoppedLineIsDropped() {
        var queue = readyQueue()
        _ = queue.enqueue("Long answer.")
        _ = queue.received(chunkFor: 1)
        _ = queue.stop()
        let result9 = queue.received(chunkFor: 1)
        #expect(!result9)
        queue.played(chunkFor: 1)
        queue.finished(1)
        let result10 = queue.enqueue("Next.")
        #expect(result10 == [.make(line: 2, text: "Next.")])
        let result11 = queue.received(chunkFor: 2)
        #expect(result11)
    }

    @Test func stopWhenSilentDoesNothing() {
        var queue = readyQueue()
        let result12 = queue.stop()
        #expect(result12.isEmpty)
    }

    @Test func linesNotYetSentNeedNoCancel() {
        var queue = SpeechQueue()
        _ = queue.enqueue("Waiting.")
        let result13 = queue.stop()
        #expect(result13 == [.flushPlayer])
    }

    @Test func losingTheHelperDropsEverythingAndWaitsForTheNextOne() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here.")
        let result14 = queue.helperLost()
        #expect(result14 == [.flushPlayer])
        let result15 = queue.enqueue("Line two here.")
        #expect(result15.isEmpty)
        let result16 = queue.helperBecameReady()
        #expect(result16 == [.make(line: 2, text: "Line two here.")])
    }
}

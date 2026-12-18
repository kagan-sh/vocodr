import CappuccinoCore
import Testing

struct SpeechQueueTests {
    private func readyQueue() -> SpeechQueue {
        var queue = SpeechQueue()
        _ = queue.helperBecameReady()
        return queue
    }

    @Test func sendsEachSentenceAsALineWhenTheOneBeforeIsMade() {
        var queue = readyQueue()
        let result1 = queue.enqueue("I found it. I fixed it.")
        #expect(result1 == [.make(line: 1, text: "I found it.")])
        #expect(queue.isSpeaking)
        #expect(queue.queued == 1)
        #expect(queue.finished(1) == [.make(line: 2, text: "I fixed it.")])
    }

    @Test func turnsOnlyTheLineItSendsIntoSpokenWords() {
        var queue = readyQueue()
        let long = (1...500).map { "Step \($0) of PR 314 is done." }.joined(separator: " ")
        let first = queue.enqueue(long)
        #expect(first == [.make(line: 1, text: "Step one of P.R. three hundred fourteen is done.")])
        #expect(queue.queued == 499)
        #expect(queue.finished(1) == [.make(line: 2, text: "Step two of P.R. three hundred fourteen is done.")])
    }

    @Test func holdsLinesUntilTheHelperIsReady() {
        var queue = SpeechQueue()
        let result2 = queue.enqueue("Line one here. Line two here.")
        #expect(result2.isEmpty)
        #expect(queue.queued == 1)
        let result3 = queue.helperBecameReady()
        #expect(result3 == [.make(line: 1, text: "Line one here.")])
        let result4 = queue.enqueue("Line three here.")
        #expect(result4.isEmpty)
        #expect(queue.finished(1) == [.make(line: 2, text: "Line two here.")])
        #expect(queue.finished(2) == [.make(line: 3, text: "Line three here.")])
    }

    @Test func aLineEndsWhenItIsMadeAndAllItsAudioHasPlayed() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here. Line two here.")
        let result5 = queue.received(chunkFor: 1)
        #expect(result5)
        let result6 = queue.received(chunkFor: 1)
        #expect(result6)
        _ = queue.finished(1)
        queue.played(chunkFor: 1)
        #expect(queue.queued == 1)
        queue.played(chunkFor: 1)
        #expect(queue.queued == 0)
        #expect(queue.isSpeaking)
        let result7 = queue.received(chunkFor: 2)
        #expect(result7)
        queue.played(chunkFor: 2)
        _ = queue.finished(2)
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
        _ = queue.finished(1)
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

import VocodrCore
import Testing

struct SpeechQueueTests {
    private func readyQueue() -> SpeechQueue {
        var queue = SpeechQueue()
        _ = queue.helperBecameReady()
        return queue
    }

    @Test func sendsEachSentenceAsALineWhenTheOneBeforeIsMade() {
        var queue = readyQueue()
        let result1 = queue.enqueue("I found it. I fixed it.", tone: .normal)
        #expect(result1 == [.make(line: 1, text: "I found it.", tone: .normal)])
        #expect(queue.isSpeaking)
        #expect(queue.queued == 1)
        #expect(queue.finished(1) == [.make(line: 2, text: "I fixed it.", tone: .normal)])
    }

    @Test func everySentenceKeepsTheToneOfItsSay() {
        var queue = readyQueue()
        #expect(
            queue.enqueue("I found the bug. It is in the parser.", tone: .serious) == [
                .make(line: 1, text: "I found the bug.", tone: .serious)
            ])
        #expect(queue.enqueue("All tests pass now.", tone: .happy).isEmpty)
        #expect(queue.finished(1) == [.make(line: 2, text: "It is in the parser.", tone: .serious)])
        #expect(queue.finished(2) == [.make(line: 3, text: "All tests pass now.", tone: .happy)])
    }

    @Test func turnsOnlyTheLineItSendsIntoSpokenWords() {
        var queue = readyQueue()
        let long = (1...500).map { "Step \($0) of PR 314 is done." }.joined(separator: " ")
        let first = queue.enqueue(long, tone: .normal)
        #expect(
            first == [.make(line: 1, text: "Step one of pull request three hundred fourteen is done.", tone: .normal)])
        #expect(queue.queued == 499)
        #expect(
            queue.finished(1) == [
                .make(line: 2, text: "Step two of pull request three hundred fourteen is done.", tone: .normal)
            ])
    }

    @Test func holdsLinesUntilTheHelperIsReady() {
        var queue = SpeechQueue()
        let result2 = queue.enqueue("Line one here. Line two here.", tone: .normal)
        #expect(result2.isEmpty)
        #expect(queue.queued == 1)
        let result3 = queue.helperBecameReady()
        #expect(result3 == [.make(line: 1, text: "Line one here.", tone: .normal)])
        let result4 = queue.enqueue("Line three here.", tone: .normal)
        #expect(result4.isEmpty)
        #expect(queue.finished(1) == [.make(line: 2, text: "Line two here.", tone: .normal)])
        #expect(queue.finished(2) == [.make(line: 3, text: "Okay, line three here.", tone: .normal)])
    }

    @Test func aLineEndsWhenItIsMadeAndAllItsAudioHasPlayed() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here. Line two here.", tone: .normal)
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
        _ = queue.enqueue("Line one here. Line two here. Line three here.", tone: .normal)
        _ = queue.received(chunkFor: 1)
        let result8 = queue.stop()
        #expect(result8 == [.cancel(through: 3), .flushPlayer])
        #expect(!queue.isSpeaking)
        #expect(queue.queued == 0)
    }

    @Test func audioForAStoppedLineIsDropped() {
        var queue = readyQueue()
        _ = queue.enqueue("Long answer.", tone: .normal)
        _ = queue.received(chunkFor: 1)
        _ = queue.stop()
        let result9 = queue.received(chunkFor: 1)
        #expect(!result9)
        queue.played(chunkFor: 1)
        _ = queue.finished(1)
        let result10 = queue.enqueue("Next.", tone: .normal)
        #expect(result10 == [.make(line: 2, text: "Okay, next.", tone: .normal)])
        let result11 = queue.received(chunkFor: 2)
        #expect(result11)
    }

    @Test func skipsALineWithNothingToSay() {
        var queue = readyQueue()
        #expect(
            queue.enqueue("I found the bug today.\n```", tone: .normal) == [
                .make(line: 1, text: "I found the bug today.", tone: .normal)
            ])
        _ = queue.received(chunkFor: 1)
        #expect(queue.finished(1).isEmpty)
        #expect(queue.isSpeaking)
        queue.played(chunkFor: 1)
        #expect(!queue.isSpeaking)
    }

    @Test func saysNothingForASayOfOnlySymbols() {
        var queue = readyQueue()
        #expect(queue.enqueue("✅", tone: .normal).isEmpty)
        #expect(!queue.isSpeaking)
    }

    @Test func stopWhenSilentDoesNothing() {
        var queue = readyQueue()
        let result12 = queue.stop()
        #expect(result12.isEmpty)
    }

    @Test func linesNotYetSentNeedNoCancel() {
        var queue = SpeechQueue()
        _ = queue.enqueue("Waiting.", tone: .normal)
        let result13 = queue.stop()
        #expect(result13 == [.flushPlayer])
    }

    @Test func losingTheHelperDropsEverythingAndWaitsForTheNextOne() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here.", tone: .normal)
        let result14 = queue.helperLost()
        #expect(result14 == [.flushPlayer])
        let result15 = queue.enqueue("Line two here.", tone: .normal)
        #expect(result15.isEmpty)
        let result16 = queue.helperBecameReady()
        #expect(result16 == [.make(line: 2, text: "Okay, line two here.", tone: .normal)])
    }
}

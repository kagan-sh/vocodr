import Testing
import VocodrCore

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
        let result5 = queue.received(chunkFor: 1, lasting: .zero)
        #expect(result5)
        let result6 = queue.received(chunkFor: 1, lasting: .zero)
        #expect(result6)
        _ = queue.finished(1)
        queue.played(chunkFor: 1)
        #expect(queue.queued == 1)
        queue.played(chunkFor: 1)
        #expect(queue.queued == 0)
        #expect(queue.isSpeaking)
        let result7 = queue.received(chunkFor: 2, lasting: .zero)
        #expect(result7)
        queue.played(chunkFor: 2)
        _ = queue.finished(2)
        #expect(!queue.isSpeaking)
    }

    @Test func stopCancelsTheHelperAndFlushesThePlayer() {
        var queue = readyQueue()
        _ = queue.enqueue("Line one here. Line two here. Line three here.", tone: .normal)
        _ = queue.received(chunkFor: 1, lasting: .zero)
        let result8 = queue.stop()
        #expect(result8 == [.cancel(through: 3), .flushPlayer])
        #expect(!queue.isSpeaking)
        #expect(queue.queued == 0)
    }

    @Test func audioForAStoppedLineIsDropped() {
        var queue = readyQueue()
        _ = queue.enqueue("Long answer.", tone: .normal)
        _ = queue.received(chunkFor: 1, lasting: .zero)
        _ = queue.stop()
        let result9 = queue.received(chunkFor: 1, lasting: .zero)
        #expect(!result9)
        queue.played(chunkFor: 1)
        _ = queue.finished(1)
        let result10 = queue.enqueue("Next.", tone: .normal)
        #expect(result10 == [.make(line: 2, text: "Okay, next.", tone: .normal)])
        let result11 = queue.received(chunkFor: 2, lasting: .zero)
        #expect(result11)
    }

    @Test func skipsALineWithNothingToSay() {
        var queue = readyQueue()
        #expect(
            queue.enqueue("I found the bug today.\n```", tone: .normal) == [
                .make(line: 1, text: "I found the bug today.", tone: .normal)
            ])
        _ = queue.received(chunkFor: 1, lasting: .zero)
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

    @Test func switchingEnginesKeepsLinesNotYetSent() {
        var queue = readyQueue()
        _ = queue.enqueue("First line here. Second line here. Third line here.", tone: .normal)
        #expect(queue.helperReplaced() == [.flushPlayer])
        #expect(queue.queued == 1)
        #expect(queue.helperBecameReady() == [.make(line: 2, text: "Second line here.", tone: .normal)])
    }

    @Test func switchingEnginesBeforeAnythingWasSentKeepsTheQueue() {
        var queue = SpeechQueue()
        _ = queue.enqueue("Waiting line here.", tone: .normal)
        #expect(queue.helperReplaced().isEmpty)
        #expect(
            queue.helperBecameReady() == [.make(line: 1, text: "Okay, waiting line here.", tone: .normal)])
    }

    @Test func switchingEnginesDropsTheLineSentAheadAndKeepsTheRest() {
        var queue = readyQueue()
        _ = queue.enqueue("First line here. Second line here. Third line here.", tone: .normal)
        _ = queue.received(chunkFor: 1, lasting: .zero)
        _ = queue.finished(1)
        #expect(queue.helperReplaced() == [.flushPlayer])
        #expect(queue.helperBecameReady() == [.make(line: 3, text: "Third line here.", tone: .normal)])
    }

    @Test func switchingEnginesClearsThePreviousFamilySpeakerOverride() {
        var queue = readyQueue()
        let first = queue.enqueue("First line here. Second line here.", tone: .normal, speaker: "female")
        #expect(first == [.make(line: 1, text: "First line here.", tone: .normal, speaker: "female")])
        #expect(queue.helperReplaced() == [.flushPlayer])
        #expect(queue.helperBecameReady() == [.make(line: 2, text: "Second line here.", tone: .normal)])
    }

    @Test func dropsLinesThatPlayNothingAndGoesOnWithTheRest() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Line one here. Line two here. Line three here.", tone: .normal)
        _ = queue.received(chunkFor: 1, lasting: .seconds(1))
        _ = queue.finished(1)
        #expect(queue.checkStall(at: start).isEmpty)
        _ = queue.received(chunkFor: 2, lasting: .seconds(1))
        #expect(queue.checkStall(at: start + .seconds(10.9)).isEmpty)
        #expect(
            queue.checkStall(at: start + .seconds(11)) == [
                .cancel(through: 2), .flushPlayer, .make(line: 3, text: "Line three here.", tone: .normal),
            ])
        #expect(queue.isSpeaking)
        #expect(queue.queued == 0)
        let late = queue.received(chunkFor: 1, lasting: .seconds(1))
        #expect(!late)
    }

    @Test func aStallAfterEverythingWasMadeOnlyFlushesThePlayer() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Only line.", tone: .normal)
        _ = queue.received(chunkFor: 1, lasting: .zero)
        _ = queue.finished(1)
        _ = queue.checkStall(at: start)
        #expect(queue.checkStall(at: start + SpeechQueue.stallLimit) == [.flushPlayer])
        #expect(!queue.isSpeaking)
    }

    @Test func playedAudioKeepsTheWatchQuiet() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Long line here.", tone: .normal)
        for second in 0..<30 {
            _ = queue.received(chunkFor: 1, lasting: .seconds(1))
            queue.played(chunkFor: 1)
            #expect(queue.checkStall(at: start + .seconds(second)).isEmpty)
        }
    }

    @Test func holdingPlaybackIsNotAStall() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Held line.", tone: .normal)
        _ = queue.checkStall(at: start)
        queue.hold(true)
        #expect(queue.checkStall(at: start + .seconds(60)).isEmpty)
        queue.hold(false)
        #expect(queue.checkStall(at: start + .seconds(61)).isEmpty)
        #expect(queue.checkStall(at: start + .seconds(71)) == [.flushPlayer, .restartHelper])
    }

    @Test func waitingForTheHelperToLoadIsNotAStall() {
        var queue = SpeechQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Early line.", tone: .normal)
        _ = queue.checkStall(at: start)
        #expect(queue.checkStall(at: start + .seconds(60)).isEmpty)
        #expect(queue.isSpeaking)
    }

    @Test func audioPilingUpUnplayedDoesNotPutTheStallOff() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Line one here. Line two here. Line three here.", tone: .normal)
        for line in 1...3 {
            _ = queue.received(chunkFor: line, lasting: .seconds(3))
            _ = queue.finished(line)
        }
        _ = queue.checkStall(at: start)
        #expect(queue.checkStall(at: start + SpeechQueue.stallLimit + .seconds(3)) == [.flushPlayer])
        #expect(!queue.isSpeaking)
    }

    @Test func pausedStallWatchResetsClockForConcurrentExport() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Queued line.", tone: .normal)
        _ = queue.checkStall(at: start)
        #expect(queue.checkStall(at: start + .seconds(20), paused: true).isEmpty)
        #expect(queue.checkStall(at: start + .seconds(21), paused: false).isEmpty)
        #expect(queue.checkStall(at: start + .seconds(31), paused: false) == [.flushPlayer, .restartHelper])
    }

    @Test(arguments: [false, true])
    func staleEventsFromADroppedLineDoNotHideASilentHelper(audio: Bool) {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("First line here.", tone: .normal)
        _ = queue.stop()
        _ = queue.enqueue("Second line here.", tone: .normal)
        _ = queue.checkStall(at: start)
        if audio {
            let accepted = queue.received(chunkFor: 1, lasting: .zero)
            #expect(!accepted)
        } else {
            let effects = queue.finished(1)
            #expect(effects.isEmpty)
        }
        #expect(queue.checkStall(at: start + .seconds(11)) == [.flushPlayer, .restartHelper])
    }

    @Test func aHelperThatGoesSilentMidLineIsRestarted() {
        var queue = readyQueue()
        let start = ContinuousClock.now
        _ = queue.enqueue("Line one here. Line two here.", tone: .normal)
        _ = queue.received(chunkFor: 1, lasting: .seconds(1))
        queue.played(chunkFor: 1)
        _ = queue.checkStall(at: start)
        #expect(queue.checkStall(at: start + .seconds(11)) == [.flushPlayer, .restartHelper])
        #expect(!queue.isSpeaking)
        #expect(queue.enqueue("Next.", tone: .normal).isEmpty)
        #expect(queue.helperBecameReady() == [.make(line: 3, text: "Okay, next.", tone: .normal)])
    }
}

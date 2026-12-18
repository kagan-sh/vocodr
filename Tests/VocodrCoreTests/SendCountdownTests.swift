import Testing
import VocodrCore

struct SendCountdownTests {
    // Runs the countdown without waiting. The wait numbered `cancelAt` (from 1) cancels the task, as Esc
    // or a new take does.
    private func run(enabled: Bool = true, cancelAt: Int? = nil) async -> (
        shown: [Int], waited: [Duration], sent: Int
    ) {
        var shown: [Int] = []
        var waited: [Duration] = []
        var sent = 0
        await SendCountdown.run(
            enabled: enabled,
            show: { shown.append($0) },
            sleep: {
                waited.append($0)
                guard waited.count == cancelAt else { return }
                withUnsafeCurrentTask { $0?.cancel() }
                throw CancellationError()
            },
            send: { sent += 1 })
        return (shown, waited, sent)
    }

    @Test func countsDownEachSecondThenSendsOnce() async {
        let run = await run()
        #expect(run.shown == [3, 2, 1])
        #expect(run.waited == [.seconds(1), .seconds(1), .seconds(1)])
        #expect(run.sent == 1)
    }

    @Test func neverShowsOrSendsWhenOff() async {
        let run = await run(enabled: false)
        #expect(run.shown.isEmpty)
        #expect(run.sent == 0)
    }

    @Test(arguments: 1...SendCountdown.seconds)
    func neverSendsAfterACancel(_ wait: Int) async {
        let run = await run(cancelAt: wait)
        #expect(run.shown == Array([3, 2, 1].prefix(wait)))
        #expect(run.sent == 0)
    }
}

import Testing
import VocodrCore

struct LineTaskTests {
    @Test(arguments: [
        (line: 2, through: 1, cancelled: false),
        (line: 2, through: 2, cancelled: true),
        (line: 2, through: 3, cancelled: true),
    ])
    func cancelThroughStopsOnlyTheCurrentLineUpToTheLimit(_ input: (line: Int, through: Int, cancelled: Bool)) async {
        var current = LineTask()
        let task = Task { _ = try? await Task.sleep(for: .seconds(60)) }
        current.begin(line: input.line, task: task)
        current.cancel(through: input.through)
        #expect(task.isCancelled == input.cancelled)
        if !task.isCancelled { task.cancel() }
        _ = await task.value
    }

    @Test func shuttingDownCancelsTheLineBeingMade() async {
        var current = LineTask()
        let task = Task { _ = try? await Task.sleep(for: .seconds(60)) }
        current.begin(line: 1, task: task)
        current.cancelAll()
        #expect(task.isCancelled)
        _ = await task.value
    }

    @Test func finishedLineIsNoLongerCancelled() async {
        var current = LineTask()
        let task = Task { _ = try? await Task.sleep(for: .seconds(60)) }
        current.begin(line: 1, task: task)
        current.end()
        current.cancelAll()
        #expect(!task.isCancelled)
        task.cancel()
        _ = await task.value
    }
}

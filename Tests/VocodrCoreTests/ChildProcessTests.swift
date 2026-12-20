import Foundation
import Testing
import VocodrCore

struct ChildProcessTests {
    @Test func aCancelledTaskDoesNotTerminateBeforeTheProcessRuns() async throws {
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await ChildProcess.run(URL(filePath: "/bin/sleep"), ["0.1"])
        }
        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }

    @Test func cancellingAfterLaunchStopsTheProcess() async throws {
        let task = Task {
            try await ChildProcess.run(URL(filePath: "/bin/sleep"), ["10"])
        }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await task.value
        }
    }
}

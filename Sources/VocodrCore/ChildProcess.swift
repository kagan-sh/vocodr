import Foundation
import Synchronization

/// Runs a program to its end and returns its exit status; cancelling the task stops it.
public enum ChildProcess {
    private final class LaunchState: Sendable {
        private struct State {
            var launched = false
            var cancelled = false
        }

        private let state = Mutex(State())

        func launch(_ process: Process) throws -> Bool {
            try state.withLock { state in
                guard !state.cancelled else { return false }
                try process.run()
                state.launched = true
                return true
            }
        }

        func cancel(_ process: Process) {
            let terminate = state.withLock { state in
                state.cancelled = true
                return state.launched
            }
            if terminate { process.terminate() }
        }
    }

    public static func run(
        _ executable: URL, _ arguments: [String], environment: [String: String]? = nil, output: FileHandle? = nil
    ) async throws -> Int32 {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
        if let output {
            process.standardOutput = output
            process.standardError = output
        }
        let launchState = LaunchState()
        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, any Error>) in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do {
                    guard try launchState.launch(process) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            launchState.cancel(process)
        }
        try Task.checkCancellation()
        return status
    }
}

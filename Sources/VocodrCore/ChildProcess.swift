import Foundation

/// Runs a program to its end and returns its exit status; cancelling the task stops it.
public enum ChildProcess {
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
        let status = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Int32, any Error>) in
                process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        } onCancel: {
            process.terminate()
        }
        try Task.checkCancellation()
        return status
    }
}

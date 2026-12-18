import Foundation

private final class Marker {}

/// The built products beside this test bundle, and a way to run one.
enum Products {
    static let directory = Bundle(for: Marker.self).bundleURL.deletingLastPathComponent()
    static let cli = directory.appending(path: "VocodrCLI")

    struct Run {
        let status: Int32
        let stdout: Data
        let error: String

        var output: String { String(decoding: stdout, as: UTF8.self) }
    }

    static func run(
        _ executable: URL, _ arguments: [String], input: String = "", environment: [String: String] = [:]
    ) async throws -> Run {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        let stdin = Pipe()
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        let status = try await withCheckedThrowingContinuation { (done: CheckedContinuation<Int32, any Error>) in
            process.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
                try stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
                try stdin.fileHandleForWriting.close()
            } catch {
                done.resume(throwing: error)
            }
        }
        return Run(
            status: status,
            stdout: stdout.fileHandleForReading.readDataToEndOfFile(),
            error: String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        )
    }
}

/// A fresh folder under /tmp, short enough for a Unix socket path.
final class ScratchFolder: Sendable {
    let url = URL(filePath: "/tmp/vocodr-it-\(UUID().uuidString.prefix(8))", directoryHint: .isDirectory)

    init() throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

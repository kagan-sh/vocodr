import Foundation
import VocodrCore

enum HelperEnvironmentError: LocalizedError {
    case uvMissing
    case notBundled
    case failed(Int32)

    var errorDescription: String? {
        switch self {
        case .uvMissing: "The voice helper is installed with uv. Install it with: brew install uv"
        case .notBundled: "The voice helper project is missing from the app. Reinstall Vocodr."
        case .failed(let status): "uv could not install the voice helper (exit \(status)). See \(HelperLog.path)."
        }
    }
}

/// The helper's Python env, made by uv from the lock file inside the app. A marker holds the lock's
/// sha256, so an app update with a new lock asks for the env again instead of running a stale one.
enum HelperEnvironment {
    private static let marker = ".lock-sha256"
    private static let project = Bundle.main.url(forResource: "Helper", withExtension: nil)
    private static let uvCandidates = [
        "/opt/homebrew/bin/uv", "/usr/local/bin/uv", "~/.local/bin/uv", "~/.cargo/bin/uv",
    ]

    static func python(in folder: URL) -> URL {
        folder.appending(path: "bin/python")
    }

    static func isInstalled(in folder: URL) -> Bool {
        guard let lock = project?.appending(path: "uv.lock"), let want = try? FileHash.sha256(of: lock),
            FileManager.default.isExecutableFile(atPath: python(in: folder).path(percentEncoded: false))
        else { return false }
        return (try? String(contentsOf: folder.appending(path: marker), encoding: .utf8)) == want
    }

    static func install(in folder: URL) async throws {
        guard let project else { throw HelperEnvironmentError.notBundled }
        guard
            let uv = uvCandidates.map({ NSString(string: $0).expandingTildeInPath })
                .first(where: FileManager.default.isExecutableFile)
        else { throw HelperEnvironmentError.uvMissing }
        let process = Process()
        process.executableURL = URL(filePath: uv)
        process.arguments = ["sync", "--frozen", "--project", project.path(percentEncoded: false)]
        process.environment = [
            "HOME": NSHomeDirectory(),
            "UV_PROJECT_ENVIRONMENT": folder.path(percentEncoded: false),
        ]
        process.standardOutput = HelperLog.open()
        process.standardError = HelperLog.open()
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
        guard status == 0 else { throw HelperEnvironmentError.failed(status) }
        let lock = try FileHash.sha256(of: project.appending(path: "uv.lock"))
        try lock.write(to: folder.appending(path: marker), atomically: true, encoding: .utf8)
    }
}

enum HelperLog {
    static let url = AppPaths.support.appending(path: "helper.log")

    static var path: String {
        url.path(percentEncoded: false)
    }

    static func open() -> FileHandle? {
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = FileHandle(forWritingAtPath: path)
        _ = try? handle?.seekToEnd()
        return handle
    }
}

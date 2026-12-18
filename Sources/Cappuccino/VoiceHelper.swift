import CappuccinoCore
import Foundation

enum VoiceHelperError: Error {
    case notInstalled
    case launchFailed(String)
}

/// The Python + MLX process that turns text into audio. It reads requests on stdin,
/// writes frames on stdout, and exits when its stdin closes (when the app quits).
@MainActor
final class VoiceHelper {
    static let log = AppPaths.support.appending(path: "helper.log")
    private static let python = AppPaths.support.appending(path: "helper/bin/python")
    private static let model = AppPaths.support.appending(path: "caramel-2", directoryHint: .isDirectory)

    private var input: FileHandle?

    func start(
        onEvent: @escaping @MainActor (HelperEvent) -> Void,
        onExit: @escaping @MainActor () -> Void
    ) throws(VoiceHelperError) {
        let files = FileManager.default
        guard files.isExecutableFile(atPath: Self.python.path(percentEncoded: false)),
            files.fileExists(atPath: Self.model.appending(path: "model.safetensors").path(percentEncoded: false)),
            let script = Bundle.main.url(forResource: "voice", withExtension: "py")
        else { throw .notInstalled }

        let process = Process()
        process.executableURL = Self.python
        process.arguments = ["-I", script.path(percentEncoded: false), Self.model.path(percentEncoded: false)]
        process.environment = ["HF_HUB_OFFLINE": "1", "HOME": NSHomeDirectory()]
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = Self.openLog()
        let (frames, continuation) = AsyncStream.makeStream(of: Data.self)
        stdout.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                continuation.finish()
            } else {
                continuation.yield(data)
            }
        }
        do {
            try process.run()
        } catch {
            throw .launchFailed(error.localizedDescription)
        }
        input = stdin.fileHandleForWriting
        Task {
            var decoder = HelperFrameDecoder()
            for await data in frames {
                decoder.decode(data).forEach(onEvent)
            }
            onExit()
        }
    }

    func make(line: Int, text: String, steps: Int) {
        send(["id": line, "text": text, "steps": steps])
    }

    func cancel(through line: Int) {
        send(["cancel": line])
    }

    private func send(_ message: [String: any Sendable]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        try? input?.write(contentsOf: data + [UInt8(ascii: "\n")])
    }

    private static func openLog() -> FileHandle? {
        let path = log.path(percentEncoded: false)
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = FileHandle(forWritingAtPath: path)
        _ = try? handle?.seekToEnd()
        return handle
    }
}

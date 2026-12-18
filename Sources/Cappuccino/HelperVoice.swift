import CappuccinoCore
import Foundation

/// A voice made by the Python + MLX helper, which loads it by catalog id. The helper reads requests on
/// stdin, writes 48 kHz frames on stdout, and exits when its stdin closes.
@MainActor
final class HelperVoice: SpeechEngine {
    let sampleRate = 48_000.0
    private let voice: String
    private let model: URL
    private let environment: URL
    private var process: Process?
    private var input: FileHandle?

    init(voice: String, model: URL, environment: URL) {
        self.voice = voice
        self.model = model
        self.environment = environment
    }

    func start(onEvent: @escaping @MainActor (HelperEvent) -> Void, onExit: @escaping @MainActor (String) -> Void) {
        guard let script = Bundle.main.url(forResource: "voice", withExtension: "py", subdirectory: "Helper") else {
            return onExit("The voice helper script is missing from the app. Reinstall Cappuccino.")
        }
        let process = Process()
        process.executableURL = HelperEnvironment.python(in: environment)
        process.arguments = ["-I", script.path(percentEncoded: false), voice, model.path(percentEncoded: false)]
        process.environment = ["HF_HUB_OFFLINE": "1", "HOME": NSHomeDirectory()]
        let stdin = Pipe()
        let stdout = Pipe()
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = HelperLog.open()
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
            return onExit("The voice helper did not start: \(error.localizedDescription).")
        }
        self.process = process
        input = stdin.fileHandleForWriting
        Task {
            var decoder = HelperFrameDecoder()
            for await data in frames {
                decoder.decode(data).forEach(onEvent)
            }
            onExit("The voice helper stopped. See \(HelperLog.path).")
        }
    }

    func make(line: Int, text: String, steps: Int) {
        send(["id": line, "text": text, "steps": steps])
    }

    func cancel(through line: Int) {
        send(["cancel": line])
    }

    func shutDown() {
        try? input?.close()
        input = nil
        process?.terminate()
        process = nil
    }

    private func send(_ message: [String: any Sendable]) {
        guard let data = try? JSONSerialization.data(withJSONObject: message) else { return }
        try? input?.write(contentsOf: data + [UInt8(ascii: "\n")])
    }
}

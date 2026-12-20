import Foundation
import VocodrCore

/// A voice made by the Python + MLX helper, which loads the family's weights and speaks as the speaker.
/// The helper reads requests on stdin, writes 48 kHz frames on stdout, and exits when its stdin closes.
@MainActor
final class HelperVoice: SpeechEngine {
    let sampleRate = 48_000.0
    private let family: String
    private let speaker: String
    private let model: URL
    private let environment: URL
    private var process: Process?
    private var input: FileHandle?

    init(family: String, speaker: String, model: URL, environment: URL) {
        self.family = family
        self.speaker = speaker
        self.model = model
        self.environment = environment
    }

    func start(onEvent: @escaping @MainActor (HelperEvent) -> Void, onExit: @escaping @MainActor (String) -> Void) {
        guard let script = Bundle.main.url(forResource: "voice", withExtension: "py", subdirectory: "Helper") else {
            return onExit("The voice helper script is missing from the app. Reinstall Vocodr.")
        }
        let process = Process()
        process.executableURL = HelperEnvironment.python(in: environment)
        process.arguments = [
            "-I", script.path(percentEncoded: false), family, speaker, model.path(percentEncoded: false),
        ]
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

    func make(line: Int, text: String, steps: Int, tone: Tone, speaker: String?) {
        send(.make(line: line, text: text, steps: steps, tone: tone, speaker: speaker))
    }

    func cancel(through line: Int) {
        send(.cancel(through: line))
    }

    func shutDown() {
        try? input?.close()
        input = nil
        process?.terminate()
        process = nil
    }

    private func send(_ request: HelperRequest) {
        try? input?.write(contentsOf: request.jsonLine)
    }
}

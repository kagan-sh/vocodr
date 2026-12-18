import CappuccinoCore
import FluidAudio
import Foundation
import OSLog

/// A Kokoro voice run natively through FluidAudio on the Neural Engine: no Python. Lines are made one
/// at a time, in order, at 24 kHz.
@MainActor
final class KokoroVoice: SpeechEngine {
    let sampleRate = Double(KokoroAneConstants.sampleRate)
    private let speaker: String
    private let model: URL
    private var cancelledThrough = 0
    private var lines: AsyncStream<(line: Int, text: String)>.Continuation?
    private var task: Task<Void, Never>?
    /// The line being made now, cancelled at once when it is stopped.
    private var current: (line: Int, task: Task<Void, Never>)?

    init(speaker: String, model: URL) {
        self.speaker = speaker
        self.model = model
    }

    func start(onEvent: @escaping @MainActor (HelperEvent) -> Void, onExit: @escaping @MainActor (String) -> Void) {
        let (requests, continuation) = AsyncStream.makeStream(of: (line: Int, text: String).self)
        lines = continuation
        let manager = KokoroAneManager(defaultVoice: speaker, directory: model)
        task = Task {
            do {
                try await manager.initialize()
                for try await _ in manager.synthesizeStreaming(text: "Hello.") {}
            } catch {
                return onExit("Kokoro did not load: \(error.localizedDescription)")
            }
            onEvent(.ready)
            for await (line, text) in requests {
                guard line > cancelledThrough else {
                    onEvent(.finished(line: line))
                    continue
                }
                let speaking = Task { await speak(line, text, with: manager, onEvent: onEvent) }
                current = (line, speaking)
                await speaking.value
                current = nil
            }
        }
    }

    private func speak(
        _ line: Int, _ text: String, with manager: KokoroAneManager, onEvent: @MainActor (HelperEvent) -> Void
    ) async {
        do {
            for try await part in manager.synthesizeStreaming(text: text) {
                guard line > cancelledThrough, !Task.isCancelled else { break }
                onEvent(.audio(line: line, samples: part.samples))
            }
            onEvent(.finished(line: line))
        } catch {
            guard !Task.isCancelled, line > cancelledThrough else { return onEvent(.finished(line: line)) }
            Logger(subsystem: "sh.kagan.cappuccino", category: "voice").error("Kokoro line \(line) failed: \(error)")
            onEvent(.failed(line: line, reason: error.localizedDescription))
        }
    }

    func make(line: Int, text: String, steps: Int) {
        lines?.yield((line, text))
    }

    func cancel(through line: Int) {
        cancelledThrough = max(cancelledThrough, line)
        if let current, current.line <= line { current.task.cancel() }
    }

    func shutDown() {
        lines?.finish()
        task?.cancel()
        lines = nil
        task = nil
    }
}

import Foundation
import VocodrCore

@MainActor
final class VoiceExports {
    private var queue = VoiceExportQueue()
    private var activeCount = 0
    private var continuations: [Int: CheckedContinuation<[Float], any Error>] = [:]
    private var readyWaiters: [UUID: CheckedContinuation<Void, any Error>] = [:]

    var isBusy: Bool {
        activeCount > 0 || !queue.isEmpty
    }

    func beginExport() {
        activeCount += 1
    }

    func endExport() {
        activeCount = max(0, activeCount - 1)
    }

    func claimLine() -> Int {
        queue.claimLine()
    }

    func notifyReady() {
        let waiters = readyWaiters
        readyWaiters.removeAll()
        for (_, waiter) in waiters { waiter.resume() }
    }

    func handle(_ event: HelperEvent) -> Bool {
        if case .ready = event {
            notifyReady()
            return false
        }
        guard let handled = queue.handle(event) else { return false }
        switch handled.outcome {
        case .buffered:
            return true
        case .finished(let samples):
            continuations.removeValue(forKey: handled.line)?.resume(returning: samples)
            return true
        case .failed(let reason):
            continuations.removeValue(forKey: handled.line)?.resume(throwing: AudioExportError.failed(reason))
            return true
        }
    }

    func failAll(_ reason: String) {
        let error = AudioExportError.failed(reason)
        for line in queue.drainAll() {
            continuations.removeValue(forKey: line)?.resume(throwing: error)
        }
        let waiters = readyWaiters
        readyWaiters.removeAll()
        for (_, waiter) in waiters { waiter.resume(throwing: error) }
    }

    func waitUntilReady(timeout: Duration) async throws {
        let id = UUID()
        let timer = Task {
            try await Task.sleep(for: timeout)
            self.readyWaiters.removeValue(forKey: id)?.resume(
                throwing: AudioExportError.failed("The voice is still loading. Try again in a moment."))
        }
        defer { timer.cancel() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                readyWaiters[id] = done
            }
        } onCancel: {
            Task { @MainActor in
                self.readyWaiters.removeValue(forKey: id)?.resume(throwing: CancellationError())
            }
        }
    }

    func synthesize(line: Int, start: () -> Void) async throws -> [Float] {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                queue.begin(line: line)
                continuations[line] = done
                start()
            }
        } onCancel: {
            Task { @MainActor in
                self.queue.cancel(line: line)
                self.continuations.removeValue(forKey: line)?.resume(throwing: CancellationError())
            }
        }
    }
}

extension Voice {
    func export(_ text: String, tone: Tone, to url: URL) async throws {
        let ext = url.pathExtension.lowercased()
        guard ExportFormat(rawValue: ext) != nil else {
            throw AudioExportError.unsupportedFormat(ext.isEmpty ? "(none)" : ".\(ext)")
        }
        let (samples, sampleRate) = try await synthesizeForExport(text, tone: tone)
        try await AudioExport.write(samples, sampleRate: sampleRate, to: url)
    }

    func exportTemporaryDub(_ text: String, tone: Tone) async throws -> URL {
        let (samples, sampleRate) = try await synthesizeForExport(text, tone: tone)
        return try await AudioExport.writeTemporaryDub(samples, sampleRate: sampleRate)
    }

    private func synthesizeForExport(_ text: String, tone: Tone) async throws -> ([Float], Double) {
        let lines = Sentences.split(text).map(SpokenText.from).filter { !$0.isEmpty }
        guard !lines.isEmpty else { throw AudioExportError.failed("Nothing to export.") }
        exports.beginExport()
        defer { exports.endExport() }
        switch phase {
        case .ready: break
        case .failed(let reason): throw AudioExportError.failed(reason)
        case .loading: try await exports.waitUntilReady(timeout: .seconds(45))
        }
        guard let activeEngine = engine else { throw AudioExportError.failed("No voice engine is running.") }
        let sampleRate = activeEngine.sampleRate
        var allSamples: [Float] = []
        for sentence in lines {
            guard engine === activeEngine else {
                throw AudioExportError.failed("The voice changed while exporting.")
            }
            let line = exports.claimLine()
            let chunk = try await exports.synthesize(line: line) {
                activeEngine.make(line: line, text: sentence, steps: voiceSteps, tone: tone)
            }
            allSamples += chunk
        }
        return (allSamples, sampleRate)
    }
}

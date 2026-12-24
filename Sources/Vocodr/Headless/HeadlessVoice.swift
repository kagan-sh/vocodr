#if DEBUG
    import CoreAudio
    import Foundation
    import VocodrCore

    final class RecordedSpeech: SpeechOutput, @unchecked Sendable {
        private struct Pending {
            let task: Task<Void, Never>
            let onPlayed: @Sendable () -> Void
        }

        private struct State {
            var rate = 48_000.0
            var pace = 1.0
            var pending: [UUID: Pending] = [:]
        }

        private let lock = NSLock()
        private var state = State()
        private let events: HeadlessEvents
        nonisolated let meter: LevelMeter

        @MainActor
        init(events: HeadlessEvents) {
            self.events = events
            meter = LevelMeter()
        }

        func warm() {}

        func play(_ samples: [Float], onPlayed: @escaping @Sendable () -> Void) {
            guard !samples.isEmpty else { return onPlayed() }
            lock.lock()
            let duration = Duration.seconds(Double(samples.count) / state.rate / state.pace)
            let id = UUID()
            let task = Task.detached { [weak self] in
                try? await Task.sleep(for: duration)
                guard !Task.isCancelled else { return }
                self?.finished(id)
            }
            state.pending[id] = Pending(task: task, onPlayed: onPlayed)
            lock.unlock()
            let meter = meter
            Task { @MainActor in meter.push([0.5]) }
        }

        func play(_ cue: Cue) async {
            let name =
                switch cue {
                case .press: "press"
                case .call: "call"
                case .reply: "reply"
                }
            events.add("cue", ["cue": name])
            try? await Task.sleep(for: .seconds(cue.duration))
        }

        func flush() {
            lock.lock()
            let dropped = Array(state.pending.values)
            state.pending = [:]
            lock.unlock()
            for entry in dropped {
                entry.task.cancel()
                entry.onPlayed()
            }
        }

        func setHeld(_ held: Bool) {}

        func route(to device: AudioDeviceID) {}

        func use(sampleRate: Double) {
            lock.lock()
            state.rate = sampleRate
            lock.unlock()
        }

        func use(pace: Double) {
            lock.lock()
            state.pace = pace
            lock.unlock()
        }

        func close() {
            flush()
        }

        private func finished(_ id: UUID) {
            lock.lock()
            let entry = state.pending.removeValue(forKey: id)
            lock.unlock()
            entry?.onPlayed()
        }
    }

    @MainActor
    final class ScriptedSpeechEngine: SpeechEngine {
        let sampleRate = 48_000.0
        private let events: HeadlessEvents
        private var onEvent: (@MainActor (HelperEvent) -> Void)?
        private var tasks: [Int: Task<Void, Never>] = [:]

        init(events: HeadlessEvents) {
            self.events = events
        }

        func start(
            onEvent: @escaping @MainActor (HelperEvent) -> Void,
            onExit: @escaping @MainActor (String) -> Void
        ) {
            self.onEvent = onEvent
            Task { @MainActor in onEvent(.ready) }
        }

        func make(line: Int, text: String, steps: Int, tone: Tone, speaker: String?) {
            events.add("speak", ["line": line, "text": text, "tone": tone.rawValue, "speaker": speaker ?? ""])
            tasks[line]?.cancel()
            tasks[line] = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(2))
                guard !Task.isCancelled, let self, let onEvent = self.onEvent else { return }
                onEvent(.audio(line: line, samples: [Float](repeating: 0, count: Int(self.sampleRate * 60))))
                onEvent(.finished(line: line))
                self.tasks[line] = nil
            }
        }

        func cancel(through line: Int) {
            for (id, task) in tasks where id <= line {
                task.cancel()
                tasks[id] = nil
            }
        }

        func shutDown() {
            for task in tasks.values { task.cancel() }
            tasks = [:]
            onEvent = nil
        }
    }
#endif

#if DEBUG
    import AVFoundation
    import Foundation
    import VocodrCore

    final class HeadlessAudio: @unchecked Sendable {
        private let lock = NSLock()
        private var path: String?

        var file: String? {
            get {
                lock.lock()
                defer { lock.unlock() }
                return path
            }
            set {
                lock.lock()
                path = newValue
                lock.unlock()
            }
        }
    }

    final class FileMicrophoneCapture: MicrophoneCaptureSource, @unchecked Sendable {
        private let tap: MicrophoneTap
        private let audio: HeadlessAudio
        private let events: HeadlessEvents
        private let lock = NSLock()
        private var demand = MicrophoneDemand()
        private var feeder: Task<Void, Never>?
        private var token = 0

        init(tap: MicrophoneTap, audio: HeadlessAudio, events: HeadlessEvents) {
            self.tap = tap
            self.audio = audio
            self.events = events
        }

        func want(_ demand: MicrophoneDemand) {
            lock.lock()
            self.demand = demand
            lock.unlock()
        }

        func sync() async throws(MicrophoneError) {
            let running = lock.withLock { demand.lifecycle.running }
            if running { start() } else { stop() }
        }

        func drop() {
            stop()
        }

        private func start() {
            lock.lock()
            defer { lock.unlock() }
            guard feeder == nil, let path = audio.file else { return }
            token += 1
            let current = token
            let tap = tap
            let events = events
            events.add("audio", ["path": path, "start": true])
            feeder = Task.detached(priority: .userInitiated) { [weak self] in
                var fed = 0
                do {
                    let file = try AVAudioFile(forReading: URL(filePath: path))
                    let format = file.processingFormat
                    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024),
                        let silent = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)
                    else { return }
                    silent.frameLength = 1024
                    if let channel = silent.floatChannelData?[0] { channel.update(repeating: 0, count: 1024) }
                    let started = ContinuousClock.now
                    while !Task.isCancelled {
                        let chunk: AVAudioPCMBuffer
                        if file.framePosition < file.length {
                            buffer.frameLength = 0
                            try file.read(into: buffer, frameCount: 1024)
                            chunk = buffer
                        } else {
                            chunk = silent
                        }
                        guard chunk.frameLength > 0 else { break }
                        tap.block(chunk, AVAudioTime(sampleTime: AVAudioFramePosition(fed), atRate: format.sampleRate))
                        fed += Int(chunk.frameLength)
                        let due = started + .seconds(Double(fed) / format.sampleRate)
                        let wait = due - .now
                        if wait > .zero { try? await Task.sleep(for: wait) }
                    }
                } catch {
                    events.add("audioError", ["path": path, "error": error.localizedDescription])
                }
                events.add("audio", ["path": path, "start": false, "samples": fed])
                self?.finished(current)
            }
        }

        private func stop() {
            lock.lock()
            token += 1
            let task = feeder
            feeder = nil
            lock.unlock()
            task?.cancel()
        }

        private func finished(_ current: Int) {
            lock.lock()
            if token == current { feeder = nil }
            lock.unlock()
        }
    }
#endif

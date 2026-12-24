#if DEBUG
    import Foundation
    import VocodrCore

    final class HeadlessHearing: @unchecked Sendable {
        private let lock = NSLock()
        private var configured = Transcript(text: "Hello there.", words: [])

        func set(text: String, words: [SpokenWord]) {
            lock.lock()
            configured = Transcript(text: text, words: words)
            lock.unlock()
        }

        func transcript() -> Transcript {
            lock.lock()
            defer { lock.unlock() }
            return configured
        }
    }

    actor ScriptedTranscriber: Transcribing {
        private let events: HeadlessEvents
        private let hearing: HeadlessHearing

        init(events: HeadlessEvents, hearing: HeadlessHearing) {
            self.events = events
            self.hearing = hearing
        }

        func transcribe(_ samples: [Float]) async throws -> Transcript {
            let transcript = hearing.transcript()
            events.add(
                "heard",
                [
                    "text": transcript.text, "samples": samples.count, "words": transcript.words.count,
                ])
            return transcript
        }

        func hasRecentSpeech(in samples: [Float], tailMilliseconds: Int) async -> Bool {
            CallAudio.hasSignal(samples)
        }
    }
#endif

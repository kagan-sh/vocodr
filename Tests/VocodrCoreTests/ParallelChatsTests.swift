import Foundation
import Testing
import VocodrCore

struct ParallelChatsTests {
    @Test(arguments: [
        ("#E57D3E", UInt32(0xE57D3E), "#E57D3E"),
        ("34b37e", UInt32(0x34B37E), "#34B37E"),
        ("  #5B9BF0 ", UInt32(0x5B9BF0), "#5B9BF0"),
    ])
    func parsesValidHexColors(_ raw: String, _ rgb: UInt32, _ formatted: String) throws {
        let color = try #require(HexColor(parsing: raw))
        #expect(color.rgb == rgb)
        #expect(color.hex == formatted)
    }

    @Test(arguments: ["", "#", "#FFF", "#12345", "#1234567", "#GGGGGG", "red"])
    func rejectsInvalidHexColors(_ raw: String) {
        #expect(HexColor(parsing: raw) == nil)
    }

    @Test func speakerPaletteIsDeterministicAndCaseInsensitive() {
        let first = SpeakerIdentity(from: "Scout")
        let second = SpeakerIdentity(from: "  scout ")
        #expect(first.resolvedColor != nil)
        #expect(first.resolvedColor == second.resolvedColor)
        #expect(SpeakerIdentity().resolvedColor == nil)

        let explicit = HexColor(rgb: 0x112233)
        #expect(SpeakerIdentity(from: "Scout", color: explicit).resolvedColor == explicit)
        #expect(SpeakerIdentity(from: nil, color: explicit).resolvedColor == explicit)

        for color in HexColor.palette {
            #expect(color.liftedForDarkSurface == color)
        }
        let lifted = HexColor(rgb: 0x000000).liftedForDarkSurface
        #expect(lifted.rgb > 0x606060)
    }

    @Test func escapeGestureDistinguishesSingleSkipFromDoubleStop() {
        var gesture = EscapeGesture()
        #expect(gesture.press(at: .seconds(1)) == .skipCurrent)
        #expect(gesture.press(at: .milliseconds(1400)) == .stopAll)
        #expect(gesture.press(at: .milliseconds(1500)) == .skipCurrent)
        #expect(gesture.press(at: .milliseconds(1400)) == .skipCurrent)
        #expect(gesture.press(at: .milliseconds(2000)) == .skipCurrent)
        gesture.reset()
        #expect(gesture.press(at: .milliseconds(2100)) == .skipCurrent)
    }

    @Test func queueCountsUtterancesAndSkipsOnlyCurrentSpeaker() {
        var queue = SpeechQueue()
        _ = queue.helperBecameReady()
        let scout = SpeakerIdentity(from: "Scout")
        let builder = SpeakerIdentity(from: "Builder", color: HexColor(rgb: 0x34B37E))

        let first = queue.enqueue("First sentence here. Second sentence here.", tone: .normal, identity: scout)
        #expect(first == [.make(line: 1, text: "First sentence here.", tone: .normal)])
        #expect(queue.queued == 1)
        #expect(queue.queuedUtterances == 0)
        #expect(queue.speakingState == SpeakingState(speaker: scout, queued: 0))

        #expect(queue.enqueue("Builder finished the task.", tone: .happy, identity: builder, speaker: "female").isEmpty)
        #expect(queue.queuedUtterances == 1)
        #expect(queue.speakingState == SpeakingState(speaker: scout, queued: 1))

        let skipped = queue.skipCurrent()
        #expect(
            skipped == [
                .cancel(through: 1),
                .flushPlayer,
                .make(line: 3, text: "Builder finished the task.", tone: .happy, speaker: "female"),
            ])
        #expect(queue.queuedUtterances == 0)
        #expect(queue.speakingState == SpeakingState(speaker: builder, queued: 0))

        let cleared = queue.skipCurrent()
        #expect(cleared == [.cancel(through: 3), .flushPlayer])
        #expect(!queue.isSpeaking)
        #expect(queue.speakingState == nil)
    }

    @Test func skipCurrentResendsNextUtteranceAlreadySynthesizedAhead() {
        var queue = SpeechQueue()
        _ = queue.helperBecameReady()
        let first = SpeakerIdentity(from: "First")
        let second = SpeakerIdentity(from: "Second")

        _ = queue.enqueue("First speaker is still talking.", tone: .normal, identity: first)
        _ = queue.enqueue("Second speaker queued right behind.", tone: .happy, identity: second, speaker: "female")
        _ = queue.received(chunkFor: 1, lasting: .seconds(2))
        let sentAhead = queue.finished(1)
        #expect(
            sentAhead == [
                .make(line: 2, text: "Second speaker queued right behind.", tone: .happy, speaker: "female")
            ])
        _ = queue.received(chunkFor: 2, lasting: .seconds(1))
        _ = queue.finished(2)

        let skipped = queue.skipCurrent()
        #expect(
            skipped == [
                .cancel(through: 2),
                .flushPlayer,
                .make(line: 3, text: "Second speaker queued right behind.", tone: .happy, speaker: "female"),
            ])
        // Old flushed chunks from line 2 are ignored; line 3 stays alive.
        queue.played(chunkFor: 2)
        #expect(queue.isSpeaking)
        #expect(queue.speakingState == SpeakingState(speaker: second, queued: 0))
    }

    @Test func skipCurrentHandlesUnsentQueueAndSymbolsOnlyNextUtterance() {
        var cold = SpeechQueue()
        _ = cold.enqueue("Waiting for helper to start.", tone: .normal)
        _ = cold.enqueue("✅", tone: .normal)
        #expect(cold.skipCurrent() == [.flushPlayer])
        #expect(cold.helperBecameReady().isEmpty)
        #expect(!cold.isSpeaking)
    }

    @Test func resolvesSameFamilyVoiceOverrideAndFallsBackGracefully() throws {
        let catalog = try Catalog.decode(
            Data(
                """
                {
                  "models": [
                    {
                      "id": "caramel-2-weights", "kind": "part", "name": "Caramel Weights",
                      "description": "Weights", "languages": ["en"], "license": "MIT",
                      "engine": "caramel-2", "size": 1,
                      "sources": [{"repo": "o/r", "revision": "0123456789abcdef0123456789abcdef01234567",
                        "files": [{"path": "w.bin", "size": 1, "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}]}]
                    },
                    {
                      "id": "caramel-2-male", "kind": "voice", "name": "Caramel Male",
                      "description": "Male", "languages": ["en"], "license": "MIT",
                      "engine": "caramel-2", "size": 0, "sources": [], "requires": ["caramel-2-weights"], "speaker": "male"
                    },
                    {
                      "id": "caramel-2-female", "kind": "voice", "name": "Caramel Female",
                      "description": "Female", "languages": ["en"], "license": "MIT",
                      "engine": "caramel-2", "size": 0, "sources": [], "requires": ["caramel-2-weights"], "speaker": "female"
                    },
                    {
                      "id": "kokoro-heart", "kind": "voice", "name": "Kokoro Heart",
                      "description": "Kokoro", "languages": ["en"], "license": "Apache-2.0",
                      "engine": "kokoro", "size": 1,
                      "sources": [{"repo": "o/k", "revision": "0123456789abcdef0123456789abcdef01234567",
                        "files": [{"path": "k.json", "size": 1, "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}]}],
                      "speaker": "af_heart"
                    },
                    {
                      "id": "kokoro-bella", "kind": "voice", "name": "Kokoro Bella",
                      "description": "Kokoro", "languages": ["en"], "license": "Apache-2.0",
                      "engine": "kokoro", "size": 1,
                      "sources": [{"repo": "o/k", "revision": "0123456789abcdef0123456789abcdef01234567",
                        "files": [{"path": "b.json", "size": 1, "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}]}],
                      "speaker": "af_bella"
                    },
                    {
                      "id": "qwen3-weights", "kind": "part", "name": "Qwen Weights",
                      "description": "Weights", "languages": ["en"], "license": "Apache-2.0",
                      "engine": "qwen3-tts", "size": 1,
                      "sources": [{"repo": "o/q", "revision": "0123456789abcdef0123456789abcdef01234567",
                        "files": [{"path": "q.bin", "size": 1, "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"}]}]
                    },
                    {
                      "id": "qwen3-ryan", "kind": "voice", "name": "Qwen Ryan",
                      "description": "Ryan", "languages": ["en"], "license": "Apache-2.0",
                      "engine": "qwen3-tts", "size": 0, "sources": [], "requires": ["qwen3-weights"], "speaker": "Ryan"
                    },
                    {
                      "id": "qwen3-serena", "kind": "voice", "name": "Qwen Serena",
                      "description": "Serena", "languages": ["en"], "license": "Apache-2.0",
                      "engine": "qwen3-tts", "size": 0, "sources": [], "requires": ["qwen3-weights"], "speaker": "Serena"
                    }
                  ]
                }
                """.utf8))
        let active = try #require(catalog.entry("caramel-2-male"))
        let qwenActive = try #require(catalog.entry("qwen3-ryan"))
        let kokoroActive = try #require(catalog.entry("kokoro-heart"))

        #expect(VoiceResolution.resolve(requested: nil, active: active, catalog: catalog) { _ in true } == .active)
        #expect(
            VoiceResolution.resolve(requested: "caramel-2-male", active: active, catalog: catalog) { _ in true }
                == .active)
        #expect(
            VoiceResolution.resolve(requested: "caramel-2-female", active: active, catalog: catalog) { _ in true }
                == .speaker("female"))
        #expect(
            VoiceResolution.resolve(requested: "qwen3-serena", active: qwenActive, catalog: catalog) { _ in true }
                == .speaker("Serena"))

        let kokoroSameEngine = VoiceResolution.resolve(
            requested: "kokoro-bella", active: kokoroActive, catalog: catalog
        ) { _ in true }
        if case .fallback(let notice) = kokoroSameEngine {
            #expect(notice.contains("cannot switch speakers inline"))
        } else {
            Issue.record("expected inline-switch fallback for Kokoro-to-Kokoro")
        }

        let missing = VoiceResolution.resolve(requested: "caramel-2-female", active: active, catalog: catalog) {
            $0.id == "caramel-2-male"
        }
        if case .fallback(let notice) = missing {
            #expect(notice.contains("not downloaded"))
            #expect(notice.contains("Caramel Female"))
        } else {
            Issue.record("expected fallback for uninstalled voice")
        }

        let crossEngine = VoiceResolution.resolve(requested: "kokoro-heart", active: active, catalog: catalog) { _ in
            true
        }
        if case .fallback(let notice) = crossEngine {
            #expect(notice.contains("different engine"))
        } else {
            Issue.record("expected fallback for cross-engine voice")
        }

        let unknown = VoiceResolution.resolve(requested: "ghost-voice", active: active, catalog: catalog) {
            $0.id == "caramel-2-male"
        }
        if case .fallback(let notice) = unknown {
            #expect(notice.contains("unknown"))
            #expect(notice.contains("caramel-2-male"))
        } else {
            Issue.record("expected fallback for unknown voice")
        }
    }
}

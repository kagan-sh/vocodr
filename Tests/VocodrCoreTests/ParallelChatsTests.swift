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

    @Test func liftedColorReachesFortyFiveToOneOnTheDarkSurface() {
        func luminance(_ rgb: UInt32) -> Double {
            func channel(_ value: UInt32) -> Double {
                let c = Double(value) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel((rgb >> 16) & 0xFF) + 0.7152 * channel((rgb >> 8) & 0xFF)
                + 0.0722 * channel(rgb & 0xFF)
        }
        func contrast(_ first: UInt32, _ second: UInt32) -> Double {
            let a = luminance(first)
            let b = luminance(second)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
        let surface = UInt32(0x0C101B)
        let inputs = [UInt32(0x000000), 0x112233, 0x0000FF] + HexColor.palette.map(\.rgb)
        for rgb in inputs {
            let color = HexColor(rgb: rgb)
            let lifted = color.liftedForDarkSurface
            #expect(contrast(lifted.rgb, surface) >= 4.5)
            if contrast(rgb, surface) >= 4.5 { #expect(lifted == color) }
        }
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
        let catalog = try Fixture.catalog([
            Fixture.entry("caramel-2-weights", kind: "part", engine: "caramel-2"),
            Fixture.entry(
                "caramel-2-male", kind: "voice", engine: "caramel-2", size: 0, requires: ["caramel-2-weights"],
                speaker: "male"),
            Fixture.entry(
                "caramel-2-female", kind: "voice", engine: "caramel-2", size: 0, requires: ["caramel-2-weights"],
                speaker: "female"),
            Fixture.entry("kokoro-heart", kind: "voice", engine: "kokoro", speaker: "af_heart"),
            Fixture.entry("kokoro-bella", kind: "voice", engine: "kokoro", speaker: "af_bella"),
            Fixture.entry("qwen3-weights", kind: "part", engine: "qwen3-tts"),
            Fixture.entry(
                "qwen3-ryan", kind: "voice", engine: "qwen3-tts", size: 0, requires: ["qwen3-weights"], speaker: "Ryan"),
            Fixture.entry(
                "qwen3-serena", kind: "voice", engine: "qwen3-tts", size: 0, requires: ["qwen3-weights"],
                speaker: "Serena"),
        ])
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
            #expect(notice.contains("caramel-2-female"))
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

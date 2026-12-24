import Testing
import VocodrCore

struct SquareVoiceTests {
    @Test func listeningNodsAtAPauseAfterAPhrase() {
        var listener = SquareListener()
        var nod: Double?
        for step in 0..<8 { #expect(listener.hear(0.7, at: Double(step) * 0.1) == nil) }
        for step in 8..<12 {
            let next = listener.hear(0.05, at: Double(step) * 0.1)
            if nod == nil { nod = next }
        }
        #expect((nod ?? 0) > 0)
        #expect(listener.hear(0.05, at: 1.3) == nil)
    }

    @Test func silenceAloneNeverNods() {
        var listener = SquareListener()
        for step in 0..<12 { #expect(listener.hear(0.05, at: Double(step) * 0.1) == nil) }
    }

    @Test func listeningLeansInWhenSoft() {
        var listener = SquareListener()
        for step in 0...5 { _ = listener.hear(0.2, at: Double(step) * 0.1) }
        #expect(listener.lean > 0)
        var loud = SquareListener()
        for step in 0...8 { _ = loud.hear(step < 4 ? 0.2 : 0.8, at: Double(step) * 0.1) }
        #expect(loud.lean < 0.1)
    }

    @Test func speakingBeatsOnLoudSyllables() {
        var speaker = SquareSpeaker()
        var beats = 0
        for (index, level) in [0.1, 0.85, 0.2, 0.8].enumerated() {
            if case .beat = speaker.hear(level, at: Double(index) * 0.1) { beats += 1 }
        }
        #expect(beats >= 2)
    }

    @Test func speakingGlancesAsideBetweenPhrases() {
        var speaker = SquareSpeaker()
        var glance: Double?
        for (index, level) in [0.1, 0.8, 0.1, 0.1, 0.1, 0.1, 0.1].enumerated() {
            if case .glanceAside(let side) = speaker.hear(level, at: Double(index) * 0.1) { glance = side }
        }
        #expect(glance != nil)
    }
}

import VocodrCore
import Testing

struct VoiceSkillTests {
    @Test func isAnInstallableSkill() throws {
        let lines = VoiceSkill.text.components(separatedBy: "\n")
        let end = try #require(lines.dropFirst().firstIndex(of: "---"))
        let header = lines[1..<end]
        #expect(lines.first == "---")
        #expect(header.contains("name: vocodr"))
        #expect(header.contains { $0.hasPrefix("description: ") && $0.contains("vocodr say") })
    }

    @Test func toneRuleNamesEveryToneTheCLITakes() {
        for tone in Tone.allCases where tone != .normal {
            #expect(VoiceSkill.text.contains("`--tone \(tone.rawValue)`"))
        }
        #expect(!VoiceSkill.text.contains("excited"))
        #expect(VoiceSkill.text.contains("never whether you speak"))
    }

    @Test func voiceLinePointsAtTheSkill() {
        #expect(PasteText.voiceLine.contains("`vocodr skill`"))
        #expect(PasteText.voiceLine.contains("`vocodr say`"))
    }
}

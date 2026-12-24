import Testing
import VocodrCore

struct VoiceSkillTests {
    @Test func isAnInstallableSkill() throws {
        let lines = VoiceSkill.text.components(separatedBy: "\n")
        let end = try #require(lines.dropFirst().firstIndex(of: "---"))
        let header = lines[1..<end]
        #expect(lines.first == "---")
        #expect(header.contains("name: vocodr"))
        #expect(header.contains { $0.hasPrefix("description: ") && $0.contains("vocodr say") })
    }

    @Test func scopeRuleIsTheFirstSection() throws {
        let sections = VoiceSkill.text.components(separatedBy: "\n## ").dropFirst()
        let first = try #require(sections.first)
        #expect(first.hasPrefix("First, every reply: speak or not?"))
        for trap in ["typed follow-up", "orchestrator event", "wake-up", "summary of a resumed"] {
            #expect(first.contains(trap), "scope rule names \(trap)")
        }
    }

    @Test func lengthFollowsTheQuestion() {
        #expect(VoiceSkill.text.contains("eight to forty words"))
        #expect(VoiceSkill.text.contains("sixty to a"))
        #expect(!VoiceSkill.text.contains("At most 40 words"))
    }

    @Test func speakerRuleNamesEveryIdentityFlag() {
        for flag in ["--from", "--color", "--voice"] {
            #expect(VoiceSkill.text.contains("`\(flag) "), "speaker rule names \(flag)")
        }
        #expect(VoiceSkill.text.contains("same name every time"))
        #expect(VoiceSkill.text.contains("label for the pill, not speech"))
    }

    @Test func toneRuleNamesEveryToneTheCLITakes() {
        for tone in Tone.allCases where tone != .normal {
            #expect(VoiceSkill.text.contains("`--tone \(tone.rawValue)`"))
        }
        #expect(!VoiceSkill.text.contains("excited"))
        #expect(VoiceSkill.text.contains("never whether you speak"))
    }

    @Test func theSkillQuotesTheVoiceLineItWaitsFor() throws {
        let colon = try #require(PasteText.voiceLine.firstIndex(of: ":"))
        let opening = PasteText.voiceLine.dropFirst()[...colon]
        #expect(VoiceSkill.text.contains("(\"\(opening)"))
    }

    @Test func voiceLinePointsAtTheSkill() {
        #expect(PasteText.voiceLine.contains("`vocodr skill`"))
        #expect(PasteText.voiceLine.contains("`vocodr say`"))
    }

    @Test(arguments: [
        ("vocodr", "&& vocodr skill >"),
        (
            "/Applications/Vocodr.app/Contents/Helpers/vocodr",
            "&& /Applications/Vocodr.app/Contents/Helpers/vocodr skill >"
        ),
        (
            "/Volumes/T D/Vocodr.app/Contents/Helpers/vocodr",
            "&& '/Volumes/T D/Vocodr.app/Contents/Helpers/vocodr' skill >"
        ),
    ])
    func installCommandRunsTheGivenCLI(_ cli: String, _ part: String) {
        let command = VoiceSkill.installCommand(cli: cli)
        #expect(command.hasPrefix("mkdir -p ~/.claude/skills/vocodr "))
        #expect(command.contains(part))
        #expect(command.hasSuffix("> ~/.claude/skills/vocodr/SKILL.md"))
    }
}

@testable import VocodrCLI
import VocodrCore
import Testing

struct HelpTests {
    @Test func rootListsEveryCommand() {
        let root = Help.text(for: .root)
        for command in ["skill", "say", "stop", "status"] {
            #expect(root.contains("vocodr \(command)"))
        }
    }

    @Test func skillHelpSaysHowToInstallIt() {
        #expect(Help.text(for: .skill).contains("vocodr skill > ~/.claude/skills/vocodr/SKILL.md"))
    }
}

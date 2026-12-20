import Testing
import VocodrCore

@testable import VocodrCLI

struct HelpTests {
    @Test func rootListsEveryCommand() {
        let root = Help.text(for: .root)
        for command in ["skill", "say", "export", "stop", "status", "dict"] {
            #expect(root.contains("vocodr \(command)"))
        }
    }

    @Test func dictHelpCoversAllSubcommands() {
        let text = Help.text(for: .dict)
        for subcommand in ["list", "add", "remove"] {
            #expect(text.contains("vocodr dict \(subcommand)"))
        }
    }

    @Test func skillHelpSaysHowToInstallIt() {
        #expect(Help.text(for: .skill).contains("vocodr skill > ~/.claude/skills/vocodr/SKILL.md"))
    }
}

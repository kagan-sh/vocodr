import AppKit
import VocodrCore

/// The Services menu item "Read Aloud with Vocodr": speaks the selected text.
@MainActor
final class ReadAloudService: NSObject {
    private let commands: AgentCommands

    init(commands: AgentCommands) {
        self.commands = commands
    }

    @objc func readAloud(
        _ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard let text = pasteboard.string(forType: .string),
            case .say(let line, let tone, _, _, _) = Request.say(text, tone: .normal)
        else {
            error.pointee = "There is no text to read."
            return
        }
        if case .refused(let reason) = commands.say(line, tone: tone) { error.pointee = reason as NSString }
    }
}

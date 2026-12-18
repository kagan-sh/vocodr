import AppKit
import CappuccinoCore

/// The Services menu item "Read Aloud with Cappuccino": speaks the selected text.
@MainActor
final class ReadAloudService: NSObject {
    private let commands: AgentCommands

    init(commands: AgentCommands) {
        self.commands = commands
    }

    @objc func readAloud(
        _ pasteboard: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>
    ) {
        guard let say = pasteboard.string(forType: .string).flatMap(Request.say) else {
            error.pointee = "There is no text to read."
            return
        }
        if case .refused(let reason) = commands.respond(to: say) { error.pointee = reason as NSString }
    }
}

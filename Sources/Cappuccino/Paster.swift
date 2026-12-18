import AppKit
import Carbon.HIToolbox

enum PasteRefusal: Error {
    case secureInput
    case noAccessibility

    var message: String {
        switch self {
        case .secureInput: "Secure input is on (a password field?). Not pasted."
        case .noAccessibility: "Allow Cappuccino in Privacy & Security > Accessibility, then try again."
        }
    }
}

@MainActor
enum Paster {
    static func checkReady() throws(PasteRefusal) {
        if IsSecureEventInputEnabled() { throw .secureInput }
        let prompt = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(prompt) { throw .noAccessibility }
    }

    static func paste(_ text: String) async throws(PasteRefusal) {
        try checkReady()
        let board = NSPasteboard.general
        let saved = board.pasteboardItems?.map(copy) ?? []
        board.clearContents()
        board.setString(text, forType: .string)
        let ours = board.changeCount
        try? await Task.sleep(for: .milliseconds(60))
        postCommandV()
        try? await Task.sleep(for: .milliseconds(250))
        guard board.changeCount == ours else { return }
        board.clearContents()
        board.writeObjects(saved)
    }

    private static func copy(_ item: NSPasteboardItem) -> NSPasteboardItem {
        let copy = NSPasteboardItem()
        for type in item.types {
            if let data = item.data(forType: type) { copy.setData(data, forType: type) }
        }
        return copy
    }

    private static func postCommandV() {
        let source = CGEventSource(stateID: .privateState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}

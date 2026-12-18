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

/// Pastes text into the front app with Cmd-V and puts the person's clipboard back a moment later.
@MainActor
final class Paster {
    private static let restoreDelay: Duration = .milliseconds(250)

    private var prompted = false
    /// The person's clipboard while ours is on it, until it is put back.
    private var restore: (saved: [NSPasteboardItem], task: Task<Void, Never>)?

    /// Asks for Accessibility once; after that only checks, so a missing grant does not pop the
    /// system dialog on every press.
    func checkReady() throws(PasteRefusal) {
        if IsSecureEventInputEnabled() { throw .secureInput }
        let options = ["AXTrustedCheckOptionPrompt": !prompted] as CFDictionary
        prompted = true
        if !AXIsProcessTrustedWithOptions(options) { throw .noAccessibility }
    }

    /// Returns as soon as Cmd-V is sent; the clipboard is restored after.
    func paste(_ text: String) async throws(PasteRefusal) {
        try checkReady()
        let board = NSPasteboard.general
        let saved = restore?.saved ?? board.pasteboardItems?.map(Self.copy) ?? []
        restore?.task.cancel()
        board.clearContents()
        board.setString(text, forType: .string)
        let ours = board.changeCount
        try? await Task.sleep(for: .milliseconds(60))
        Self.postCommandV()
        restore = (saved, Task { [weak self] in
            try? await Task.sleep(for: Self.restoreDelay)
            guard !Task.isCancelled else { return }
            self?.restore = nil
            guard board.changeCount == ours else { return }
            board.clearContents()
            board.writeObjects(saved)
        })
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

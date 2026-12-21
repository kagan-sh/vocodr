import AppKit
import Carbon.HIToolbox
import VocodrCore

enum PasteRefusal: Error {
    case secureInput
    case noAccessibility
    case lockGone
    case lockUnreachable

    var message: String {
        switch self {
        case .secureInput:
            return "Secure input is on (a password field?). Not pasted."
        case .noAccessibility:
            let pane = SetupState.pastePaneName(
                macOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
            return "Allow Vocodr in Privacy & Security > \(pane), then try again."
        case .lockGone:
            return "The locked field is gone. Not pasted; following focus now."
        case .lockUnreachable:
            return "Could not reach the locked field. Not pasted."
        }
    }
}

/// Pastes text into the front app with Cmd-V and puts the person's clipboard back a moment later.
@MainActor
final class Paster {
    private static let restoreDelay: Duration = .milliseconds(250)

    private static var asked = false
    private let clipboard: ClipboardPaste<NSPasteboardItem>

    init() {
        let board = NSPasteboard.general
        clipboard = ClipboardPaste(
            read: { board.pasteboardItems?.map(Self.copy) ?? [] },
            write: { items in
                board.clearContents()
                if !items.isEmpty { board.writeObjects(items) }
                return board.changeCount
            },
            changeCount: { board.changeCount },
            sleep: { try await Task.sleep(for: $0) },
            postPaste: { Self.post(kVK_ANSI_V, flags: .maskCommand) }
        )
    }

    /// Asks for Accessibility once; after that only checks, so a missing grant does not pop the
    /// system dialog on every press. The first ask puts Vocodr in the list in System Settings.
    @discardableResult
    static func askForAccessibility() -> Bool {
        if asked { return AXIsProcessTrusted() }
        asked = true
        return AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func checkReady() throws(PasteRefusal) {
        if IsSecureEventInputEnabled() { throw .secureInput }
        if !Self.askForAccessibility() { throw .noAccessibility }
    }

    /// Returns as soon as Cmd-V is sent; the clipboard is restored after.
    func paste(_ text: String) async throws {
        let item = NSPasteboardItem()
        for (type, data) in PasteText.pasteboardItem(text) {
            item.setData(data, forType: NSPasteboard.PasteboardType(type))
        }
        try await pasteObjects([item], restoreAfter: Self.restoreDelay)
    }

    func pasteFile(at url: URL) async throws {
        let item = NSPasteboardItem()
        for (type, data) in PasteText.filePasteboardItem(url) {
            item.setData(data, forType: NSPasteboard.PasteboardType(type))
        }
        try await pasteObjects([item], restoreAfter: .milliseconds(500))
    }

    private func pasteObjects(_ objects: [NSPasteboardItem], restoreAfter delay: Duration)
        async throws
    {
        try checkReady()
        try await clipboard.paste(objects, restoreAfter: delay)
    }

    private static func copy(_ item: NSPasteboardItem) -> NSPasteboardItem {
        let copy = NSPasteboardItem()
        for type in item.types {
            if let data = item.data(forType: type) { copy.setData(data, forType: type) }
        }
        return copy
    }

    func pressReturn() throws(PasteRefusal) {
        if IsSecureEventInputEnabled() { throw .secureInput }
        Self.post(kVK_Return, flags: [])
    }

    private static func post(_ key: Int, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .privateState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: keyDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }
}

import AppKit
import Carbon.HIToolbox
import VocodrCore

enum PasteRefusal: Error {
    case secureInput
    case noAccessibility
    case lockGone
    case lockUnreachable
    case targetChanged
    case clipboardChanged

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
        case .targetChanged:
            return "The front app changed while pasting. Not pasted."
        case .clipboardChanged:
            return "Your clipboard changed while pasting. Not pasted."
        }
    }
}

/// Pastes text into the front app with Cmd-V and puts the person's clipboard back a moment later.
@MainActor
final class Paster {
    private static let restoreDelay: Duration = .milliseconds(250)

    private static var asked = false
    private let clipboard: ClipboardPaste<NSPasteboardItem>

    init(pasteboard: NSPasteboard = .general) {
        let board = pasteboard
        clipboard = ClipboardPaste(
            read: { board.pasteboardItems?.map(Self.copy) ?? [] },
            write: { items in
                board.clearContents()
                if !items.isEmpty { board.writeObjects(items) }
                return board.changeCount
            },
            changeCount: { board.changeCount },
            sleep: { try await Task.sleep(for: $0) },
            postPaste: { DesktopHost.shared.current.paste() }
        )
    }

    /// Asks for Accessibility once; after that only checks, so a missing grant does not pop the
    /// system dialog on every press. The first ask puts Vocodr in the list in System Settings.
    @discardableResult
    static func askForAccessibility() -> Bool {
        let desktop = DesktopHost.shared.current
        if asked { return desktop.accessibilityTrusted }
        asked = true
        if desktop.accessibilityTrusted { return true }
        return desktop.requestAccessibility()
    }

    func checkReady() throws(PasteRefusal) {
        if DesktopHost.shared.current.secureInput { throw .secureInput }
        if !Self.askForAccessibility() { throw .noAccessibility }
    }

    func pasteFile(at url: URL) async throws {
        try await pastePieces([.file(url)], gap: .zero, restoreAfter: .milliseconds(500))
    }

    @discardableResult
    func paste(
        _ message: Message, addingVoiceLine: Bool,
        target: (@MainActor () async -> Bool)? = nil
    ) async throws -> DesktopApp? {
        let pieces = message.pieces(addingVoiceLine: addingVoiceLine)
        guard !pieces.isEmpty else { return nil }
        let desktop = DesktopHost.shared.current
        let initialApp = desktop.frontApp()
        try await pastePieces(
            pieces, gap: PasteTiming.betweenPastes, restoreAfter: Self.restoreDelay
        ) { index in
            guard index > 0 else { return }
            if let target {
                guard await target() else { throw PasteRefusal.targetChanged }
            } else if let initialApp, desktop.frontApp() != initialApp {
                throw PasteRefusal.targetChanged
            }
        }
        return initialApp
    }

    private func pastePieces(
        _ pieces: [PastePiece], gap: Duration, restoreAfter delay: Duration,
        beforeWrite: (@MainActor (Int) async throws -> Void)? = nil
    ) async throws {
        try checkReady()
        let objects = pieces.map { piece in
            let item = NSPasteboardItem()
            let data =
                switch piece {
                case .file(let url): PasteText.filePasteboardItem(url)
                case .text(let text): PasteText.pasteboardItem(text)
                }
            for (type, value) in data {
                item.setData(value, forType: NSPasteboard.PasteboardType(type))
            }
            return item
        }
        do {
            try await clipboard.paste(objects, gap: gap, restoreAfter: delay, beforeWrite: beforeWrite)
        } catch ClipboardPasteError.clipboardChanged {
            throw PasteRefusal.clipboardChanged
        }
    }

    private static func copy(_ item: NSPasteboardItem) -> NSPasteboardItem {
        let copy = NSPasteboardItem()
        for type in item.types {
            if let data = item.data(forType: type) { copy.setData(data, forType: type) }
        }
        return copy
    }

    func pressReturn() throws(PasteRefusal) {
        if DesktopHost.shared.current.secureInput { throw .secureInput }
        DesktopHost.shared.current.pressReturn()
    }
}

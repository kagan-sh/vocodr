import AppKit
import SwiftUI

/// The pill's window. It never becomes key or active, so the front app keeps focus and receives the
/// Cmd-V, and it ignores the mouse. It is larger than the pill, so the glass can grow and shrink inside it.
final class PillPanel: NSPanel {
    private static let size = NSSize(width: 560, height: 96)

    init(content: some View) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Bottom center of the screen that holds the front app's window.
    func show() {
        if let screen = FrontScreen.find()?.visibleFrame {
            setFrameOrigin(NSPoint(x: screen.midX - frame.width / 2, y: screen.minY + 24))
        }
        orderFrontRegardless()
    }
}

/// The screen of the frontmost app's top window. Window bounds need no permission.
@MainActor
enum FrontScreen {
    static func find() -> NSScreen? {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[CFString: Any]],
            let front = windows.first(where: {
                $0[kCGWindowOwnerPID] as? pid_t == pid && $0[kCGWindowLayer] as? Int == 0
            }),
            let bounds = (front[kCGWindowBounds] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }),
            let primary = NSScreen.screens.first
        else { return NSScreen.main }
        // Window bounds are measured from the top left of the primary screen; NSScreen from its bottom left.
        let center = NSPoint(x: bounds.midX, y: primary.frame.maxY - bounds.midY)
        return NSScreen.screens.first { $0.frame.contains(center) } ?? NSScreen.main
    }
}

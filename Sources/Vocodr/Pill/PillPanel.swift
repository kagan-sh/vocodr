import AppKit
import QuartzCore
import SwiftUI
import VocodrCore

/// The pill's window. It never becomes key or active, so the front app keeps focus and receives the
/// Cmd-V. It is larger than the pill, so the glass can grow and shrink inside it.
final class PillPanel: NSPanel {
    private static let size = NSSize(width: 560, height: 96)
    private static let snapDuration = 0.2
    private static let dragDeadzone = 3.0

    private struct DragAnchor {
        let pointer: NSPoint
        let origin: NSPoint
    }

    var onMove: ((PillPosition?) -> Void)?
    var onRecenter: (() -> Void)?
    var onDragEnd: (() -> Void)?

    var isDragging: Bool { dragAnchor != nil }

    private var dragAnchor: DragAnchor?
    private var didDrag = false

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

    func show(at position: PillPosition?) {
        dragAnchor = nil
        didDrag = false
        if let screen = FrontScreen.find()?.visibleFrame {
            setFrameOrigin(PillPosition.resolvedOrigin(for: position, in: screen, panelSize: frame.size))
        }
        orderFrontRegardless()
    }

    func recenter(animated: Bool) {
        guard let visibleFrame = (screen ?? FrontScreen.find())?.visibleFrame else { return }
        move(to: PillPosition.defaultOrigin(in: visibleFrame, panelSize: frame.size), animated: animated)
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            if event.clickCount >= 2 {
                dragAnchor = nil
                didDrag = false
                onRecenter?()
                return
            }
            dragAnchor = DragAnchor(pointer: NSEvent.mouseLocation, origin: frame.origin)
            didDrag = false
        case .leftMouseDragged:
            guard let anchor = dragAnchor else {
                super.sendEvent(event)
                return
            }
            let pointer = NSEvent.mouseLocation
            let dx = pointer.x - anchor.pointer.x
            let dy = pointer.y - anchor.pointer.y
            if !didDrag {
                guard hypot(dx, dy) >= Self.dragDeadzone else { return }
                didDrag = true
            }
            let candidate = NSPoint(x: anchor.origin.x + dx, y: anchor.origin.y + dy)
            if let visibleFrame = activeVisibleFrame(for: pointer) {
                setFrameOrigin(PillPosition.clampedOrigin(candidate, in: visibleFrame, panelSize: frame.size))
            } else {
                setFrameOrigin(candidate)
            }
        case .leftMouseUp:
            guard dragAnchor != nil else {
                super.sendEvent(event)
                return
            }
            dragAnchor = nil
            let moved = didDrag
            didDrag = false
            if moved, let visibleFrame = activeVisibleFrame(for: NSEvent.mouseLocation) {
                let saved = PillPosition.from(origin: frame.origin, in: visibleFrame, panelSize: frame.size)
                if saved == nil {
                    move(
                        to: PillPosition.defaultOrigin(in: visibleFrame, panelSize: frame.size),
                        animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                    )
                }
                onMove?(saved)
            }
            onDragEnd?()
        default:
            super.sendEvent(event)
        }
    }

    private func activeVisibleFrame(for pointer: NSPoint) -> NSRect? {
        (NSScreen.screens.first { $0.frame.contains(pointer) } ?? screen ?? FrontScreen.find())?.visibleFrame
    }

    private func move(to target: NSPoint, animated: Bool) {
        guard hypot(frame.origin.x - target.x, frame.origin.y - target.y) > 0.5 else { return }
        guard animated else {
            setFrameOrigin(target)
            return
        }
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.snapDuration
            $0.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animator().setFrameOrigin(target)
        }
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

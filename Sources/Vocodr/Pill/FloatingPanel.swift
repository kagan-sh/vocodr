import AppKit
import QuartzCore
import VocodrCore

/// The window of the pill or the square: never key, so the front app gets the Cmd-V. Larger than what it
/// shows, so that can grow and move; its clear part lets clicks through only while `ignoresMouseEvents`
/// is never set, even to false.
class FloatingPanel: NSPanel {
    private static let snapDuration = 0.2
    private static let dragDeadzone = 3.0

    private struct DragAnchor {
        let pointer: NSPoint
        let origin: NSPoint
    }

    var onMove: ((PillPosition?) -> Void)?
    var onRecenter: (() -> Void)?
    var onDragEnd: (() -> Void)?
    var onClick: (() -> Void)?
    var onPress: (() -> Void)?
    var onFrameChange: (() -> Void)?

    var isDragging: Bool { dragAnchor != nil }
    var isMoving: Bool { moving != nil }

    private var dragAnchor: DragAnchor?
    private var didDrag = false
    private var moving: UUID?
    private var pillSize: CGSize
    private var bottomInset: Double
    private let home: PillPosition?
    private var pendingPosition: (position: PillPosition, visibleFrame: NSRect)?
    private var pendingClick: Task<Void, Never>?

    init(content: NSView, size: NSSize, bottomInset: Double, pillSize: CGSize = .zero, home: PillPosition? = nil) {
        self.pillSize = pillSize
        self.bottomInset = bottomInset
        self.home = home
        super.init(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        isFloatingPanel = true
        level = .statusBar
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = content
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(at position: PillPosition?) {
        pendingClick?.cancel()
        pendingClick = nil
        dragAnchor = nil
        didDrag = false
        pendingPosition = nil
        place(at: position)
        orderFrontRegardless()
    }

    private func place(at position: PillPosition?) {
        guard let screen = FrontScreen.find()?.visibleFrame else { return }
        setOriginIfNeeded(origin(for: position, in: screen))
        if pillSize == .zero, let position {
            pendingPosition = (position, screen)
        }
    }

    private func origin(for position: PillPosition?, in visibleFrame: NSRect) -> NSPoint {
        PillPosition.resolvedPanelOrigin(
            for: position ?? home, in: visibleFrame, panelSize: frame.size, pillSize: pillSize,
            bottomInset: bottomInset)
    }

    var pillFrame: NSRect {
        let origin = PillPosition.pillOrigin(
            forPanelOrigin: frame.origin, panelSize: frame.size, pillSize: pillSize, bottomInset: bottomInset)
        return NSRect(origin: origin, size: pillSize)
    }

    func recenter(animated: Bool) {
        guard let visibleFrame = (screen ?? FrontScreen.find())?.visibleFrame else { return }
        move(to: origin(for: nil, in: visibleFrame), over: animated ? Self.snapDuration : 0)
    }

    func updatePillSize(_ size: CGSize) {
        guard size.width > 0, size.height > 0, size != pillSize else { return }
        let firstSize = pillSize == .zero
        pillSize = size
        if firstSize, let pending = pendingPosition {
            pendingPosition = nil
            setOriginIfNeeded(origin(for: pending.position, in: pending.visibleFrame))
            return
        }
        reclampToScreen()
    }

    func reconfigure(size: CGSize, pillSize: CGSize, bottomInset: Double, position: PillPosition?) {
        guard size != frame.size || pillSize != self.pillSize || bottomInset != self.bottomInset else { return }
        stopMoving()
        self.pillSize = pillSize
        self.bottomInset = bottomInset
        setFrame(NSRect(origin: frame.origin, size: size), display: true)
        contentView?.frame = NSRect(origin: .zero, size: size)
        if let visibleFrame = currentVisibleFrame() {
            setOriginIfNeeded(origin(for: position, in: visibleFrame))
        }
        onFrameChange?()
    }

    func reclampToScreen() {
        guard isVisible, !isDragging, let visibleFrame = currentVisibleFrame() else { return }
        setOriginIfNeeded(
            PillPosition.clampedPanelOrigin(
                frame.origin, in: visibleFrame, panelSize: frame.size, pillSize: pillSize,
                bottomInset: bottomInset)
        )
    }

    override func sendEvent(_ event: NSEvent) {
        switch event.type {
        case .leftMouseDown:
            pendingClick?.cancel()
            pendingClick = nil
            onPress?()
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
                setFrameOrigin(
                    PillPosition.clampedPanelOrigin(
                        candidate, in: visibleFrame, panelSize: frame.size, pillSize: pillSize,
                        bottomInset: bottomInset)
                )
            } else {
                setFrameOrigin(candidate)
            }
            onFrameChange?()
        case .leftMouseUp:
            guard dragAnchor != nil else {
                super.sendEvent(event)
                return
            }
            dragAnchor = nil
            let moved = didDrag
            didDrag = false
            if moved, let visibleFrame = activeVisibleFrame(for: NSEvent.mouseLocation) {
                let saved = PillPosition.from(
                    panelOrigin: frame.origin, in: visibleFrame, panelSize: frame.size, pillSize: pillSize,
                    bottomInset: bottomInset, home: home)
                if saved == nil {
                    let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                    move(to: origin(for: nil, in: visibleFrame), over: isStill ? 0 : Self.snapDuration)
                }
                onMove?(saved)
            } else if !moved {
                pendingClick = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(NSEvent.doubleClickInterval))
                    guard !Task.isCancelled else { return }
                    self?.onClick?()
                }
            }
            onDragEnd?()
        default:
            super.sendEvent(event)
        }
    }

    private func activeVisibleFrame(for pointer: NSPoint) -> NSRect? {
        let screens = NSScreen.screens
        if screens.count <= 1 { return (screens.first ?? screen ?? NSScreen.main)?.visibleFrame }
        return (screens.first { $0.frame.contains(pointer) } ?? screen ?? FrontScreen.find())?.visibleFrame
    }

    private func currentVisibleFrame() -> NSRect? {
        let screens = NSScreen.screens
        if screens.count <= 1 { return (screens.first ?? screen ?? NSScreen.main)?.visibleFrame }
        let probe = pillSize == .zero ? frame : pillFrame
        let match = PillPosition.screenIndex(holding: probe, among: screens.map(\.frame)).map { screens[$0] }
        return (match ?? screen ?? FrontScreen.find())?.visibleFrame
    }

    private func setOriginIfNeeded(_ target: NSPoint) {
        guard hypot(frame.origin.x - target.x, frame.origin.y - target.y) > 0.5 else { return }
        setFrameOrigin(target)
    }

    func stopMoving() {
        guard isMoving else { return }
        NSAnimationContext.runAnimationGroup {
            $0.duration = 0
            animator().setFrame(frame, display: true)
        }
        moving = nil
        onFrameChange?()
    }

    func movePill(to origin: NSPoint, over duration: TimeInterval) {
        move(
            to: PillPosition.panelOrigin(
                forPillOrigin: origin, panelSize: frame.size, pillSize: pillSize, bottomInset: bottomInset),
            over: duration)
    }

    func move(to target: NSPoint, over duration: TimeInterval) {
        guard hypot(frame.origin.x - target.x, frame.origin.y - target.y) > 0.5 else { return }
        guard duration > 0 else {
            moving = nil
            setFrameOrigin(target)
            onFrameChange?()
            return
        }
        let move = UUID()
        moving = move
        NSAnimationContext.runAnimationGroup {
            $0.duration = duration
            $0.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            animator().setFrame(NSRect(origin: target, size: frame.size), display: true)
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.moving == move else { return }
                self.moving = nil
                self.onFrameChange?()
            }
        }
    }

    func unseen() -> FloatingPanel {
        #if DEBUG
            if HeadlessPanel.isActive {
                let panel = HeadlessPanel(
                    content: contentView ?? NSView(), size: frame.size, bottomInset: bottomInset, pillSize: pillSize,
                    home: home)
                panel.onMove = onMove
                panel.onRecenter = onRecenter
                panel.onDragEnd = onDragEnd
                panel.onClick = onClick
                panel.onPress = onPress
                panel.onFrameChange = onFrameChange
                panel.alphaValue = alphaValue
                return panel
            }
        #endif
        return self
    }
}

/// The screen of the frontmost app's top window. Window bounds need no permission.
@MainActor
enum FrontScreen {
    static func find() -> NSScreen? {
        let screens = NSScreen.screens
        if screens.count <= 1 { return screens.first ?? NSScreen.main }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[CFString: Any]],
            let front = windows.first(where: {
                $0[kCGWindowOwnerPID] as? pid_t == pid && $0[kCGWindowLayer] as? Int == 0
            }),
            let bounds = (front[kCGWindowBounds] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }),
            let primary = screens.first
        else { return NSScreen.main }
        // Window bounds are measured from the top left of the primary screen; NSScreen from its bottom left.
        let center = NSPoint(x: bounds.midX, y: primary.frame.maxY - bounds.midY)
        return screens.first { $0.frame.contains(center) } ?? NSScreen.main
    }
}

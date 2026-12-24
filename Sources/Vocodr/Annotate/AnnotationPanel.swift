import AppKit
import QuartzCore
import VocodrCore

struct FinishedStroke: Sendable {
    let id: UUID
    let points: [CGPoint]
    let display: CGRect
    let displayID: CGDirectDisplayID
    let scale: CGFloat
    let sample: Int
}

@MainActor
final class DrawingPanel: NSPanel {
    let displayID: CGDirectDisplayID
    private let drawingView: DrawingView
    var onStroke: ((FinishedStroke) -> Void)?
    var onSample: (() -> Int)? {
        get { drawingView.sampleAtDown }
        set { drawingView.sampleAtDown = newValue }
    }

    init(screen: NSScreen) {
        let frame = screen.frame
        let displayID =
            (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
        self.displayID = displayID
        drawingView = DrawingView(
            frame: CGRect(origin: .zero, size: frame.size), displayID: displayID,
            scale: screen.backingScaleFactor)
        super.init(
            contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = drawingView
        drawingView.onStroke = { [weak self] stroke in self?.onStroke?(stroke) }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func dismiss(_ strokeID: UUID) {
        drawingView.dismiss(strokeID)
    }
}

@MainActor
final class DrawingView: NSView {
    private final class Ink {
        let casing = CAShapeLayer()
        let ink = CAShapeLayer()
        var path = CGMutablePath()
        var points: [CGPoint] = []
        var sample = 0
        var fade: Task<Void, Never>?
    }

    private let displayID: CGDirectDisplayID
    private let scale: CGFloat
    private var inks: [UUID: Ink] = [:]
    private var active: UUID?
    var sampleAtDown: (() -> Int)?
    var onStroke: ((FinishedStroke) -> Void)?

    init(frame: CGRect, displayID: CGDirectDisplayID, scale: CGFloat) {
        self.displayID = displayID
        self.scale = scale
        super.init(frame: frame)
        wantsLayer = true
        layer?.isGeometryFlipped = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let id = UUID()
        let ink = Ink()
        for (layer, width, color) in [
            (
                ink.casing, AnnotationGeometry.inkWidth,
                NSColor(srgbRed: 239 / 255, green: 233 / 255, blue: 222 / 255, alpha: 1).cgColor
            ),
            (ink.ink, 4.0, NSColor(srgbRed: 158 / 255, green: 66 / 255, blue: 26 / 255, alpha: 1).cgColor),
        ] {
            layer.frame = bounds
            layer.fillColor = nil
            layer.strokeColor = color
            layer.lineWidth = width
            layer.lineCap = .round
            layer.lineJoin = .round
            self.layer?.addSublayer(layer)
        }
        ink.points = [point]
        ink.path.move(to: point)
        ink.path.addLine(to: CGPoint(x: point.x + 0.01, y: point.y))
        ink.sample = sampleAtDown?() ?? 0
        inks[id] = ink
        active = id
        update(id)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let active, let ink = inks[active] else { return }
        let point = convert(event.locationInWindow, from: nil)
        guard let last = ink.points.last, hypot(point.x - last.x, point.y - last.y) >= 0.5 else { return }
        append(point, to: ink, showing: active)
    }

    override func mouseUp(with event: NSEvent) {
        guard let active, let ink = inks[active] else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let last = ink.points.last, hypot(point.x - last.x, point.y - last.y) >= 0.5 {
            append(point, to: ink, showing: active)
        }
        self.active = nil
        let stroke = FinishedStroke(
            id: active, points: ink.points, display: CGRect(origin: .zero, size: bounds.size),
            displayID: displayID, scale: scale, sample: ink.sample)
        scheduleFade(active)
        onStroke?(stroke)
    }

    private func append(_ point: CGPoint, to ink: Ink, showing id: UUID) {
        ink.points.append(point)
        if ink.points.count == 2 { ink.path.move(to: ink.points[0]) }
        ink.path.addLine(to: point)
        update(id)
    }

    private func update(_ id: UUID) {
        guard let ink = inks[id] else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ink.casing.path = ink.path
        ink.ink.path = ink.path
        CATransaction.commit()
    }

    private func scheduleFade(_ id: UUID) {
        guard let ink = inks[id] else { return }
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        ink.fade = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, let ink = self.inks[id] else { return }
            if !isStill {
                CATransaction.begin()
                CATransaction.setAnimationDuration(0.4)
                ink.casing.opacity = 0
                ink.ink.opacity = 0
                CATransaction.commit()
                try? await Task.sleep(for: .milliseconds(450))
                guard !Task.isCancelled else { return }
            }
            self.remove(id)
        }
    }

    func dismiss(_ id: UUID) {
        inks[id]?.fade?.cancel()
        remove(id)
    }

    private func remove(_ id: UUID) {
        guard let ink = inks.removeValue(forKey: id) else { return }
        ink.casing.removeFromSuperlayer()
        ink.ink.removeFromSuperlayer()
    }
}

import AppKit
import OSLog
import QuartzCore
import VocodrCore

@MainActor
final class FloatingWindow {
    private static let fadeInDuration = 0.11
    private static let fadeOutDuration = 0.12
    private static let easeOut = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.3, 1)
    private static let easeIn = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)

    private(set) lazy var panel = makePanel()
    private(set) var isFadingOut = false
    private var fadeGeneration: UInt64 = 0
    private let makePanel: () -> FloatingPanel
    private let position: () -> PillPosition?
    private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "pill")

    init(position: @escaping () -> PillPosition?, makePanel: @escaping () -> FloatingPanel) {
        self.position = position
        self.makePanel = makePanel
    }

    func warm() {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.contentView?.layoutSubtreeIfNeeded()
        panel.orderOut(nil)
    }

    func show() {
        let wasFadingOut = isFadingOut
        isFadingOut = false
        fadeGeneration &+= 1
        guard !panel.isVisible || wasFadingOut || panel.alphaValue < 1 else { return }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.show(at: position())
            if !panel.isOnActiveSpace {
                logger.notice("pill pinned to another Space; a new window joins every Space")
                let neighbor = panel.neighbor
                panel.orderOut(nil)
                panel = makePanel()
                panel.stand(beside: neighbor, or: nil)
                panel.alphaValue = 0
                panel.show(at: position())
            }
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            panel.alphaValue = 1
            return
        }
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.fadeInDuration
            $0.timingFunction = Self.easeOut
            panel.animator().alphaValue = 1
        }
    }

    func hide(then done: @escaping @MainActor () -> Void) {
        guard !panel.isDragging else { return }
        fadeGeneration &+= 1
        let generation = fadeGeneration
        let panel = panel
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            isFadingOut = false
            panel.alphaValue = 0
            panel.orderOut(nil)
            return done()
        }
        isFadingOut = true
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.fadeOutDuration
            $0.timingFunction = Self.easeIn
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.fadeGeneration == generation else { return }
                self.isFadingOut = false
                panel.orderOut(nil)
                done()
            }
        }
    }

    func stand(beside neighbor: NSRect?) {
        if isFadingOut, neighbor != panel.neighbor { panel.orderOut(nil) }
        panel.stand(beside: neighbor, or: position())
    }

    func recenter() {
        guard panel.isVisible else { return }
        panel.recenter(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    }
}

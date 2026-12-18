import AppKit
import SwiftUI

/// Never becomes key or active, so the front app keeps focus and receives the Cmd-V.
final class OverlayPanel: NSPanel {
    init(dictation: Dictation) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 56),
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
        let host = NSHostingView(rootView: OverlayView(dictation: dictation))
        host.sizingOptions = []
        contentView = host
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func setVisible(_ visible: Bool) {
        guard visible else { return orderOut(nil) }
        if let screen = NSScreen.main?.visibleFrame {
            setFrameOrigin(NSPoint(x: screen.midX - frame.width / 2, y: screen.minY + 48))
        }
        orderFrontRegardless()
    }
}

private struct OverlayView: View {
    let dictation: Dictation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            icon
            Text(dictation.status.text)
                .lineLimit(2)
        }
        .font(.callout.weight(.medium))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Cappuccino: \(dictation.status.text)")
    }

    @ViewBuilder
    private var icon: some View {
        switch dictation.status {
        case .recording:
            Image(systemName: "mic.fill")
                .foregroundStyle(.red)
                .symbolEffect(.pulse, isActive: !reduceMotion)
        case .transcribing:
            ProgressView().controlSize(.small)
        default:
            Image(systemName: "exclamationmark.circle")
        }
    }
}

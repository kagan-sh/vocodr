import AppKit
import SwiftUI

/// A small panel docked to the right of System Settings while the person turns on paste access. It
/// never takes focus, follows the Settings window, and hides when that window goes away.
@MainActor
final class PermissionSidecar {
    private static let width: CGFloat = 260
    private let panel: NSPanel
    private let permissions: Permissions
    private var follow: Task<Void, Never>?

    init(permissions: Permissions, back: @escaping @MainActor () -> Void) {
        self.permissions = permissions
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: Self.width, height: 300),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        let host = NSHostingView(rootView: SidecarView(permissions: permissions, back: back))
        host.sizingOptions = [.preferredContentSize]
        panel.contentView = host
    }

    func show() {
        follow?.cancel()
        follow = Task { [weak self] in
            var seen = false
            while !Task.isCancelled, let self {
                let windows = Self.windows()
                if let settings = windows.settings, !windows.alert {
                    seen = true
                    dock(beside: settings)
                } else if seen || windows.alert {
                    panel.orderOut(nil)
                }
                permissions.refresh()
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
    }

    func close() {
        follow?.cancel()
        panel.orderOut(nil)
    }

    private func dock(beside settings: NSRect) {
        let screen = NSScreen.screens.first { $0.frame.intersects(settings) }?.visibleFrame ?? .zero
        let size = panel.frame.size
        var x = settings.maxX + 8
        if x + size.width > screen.maxX { x = settings.minX - 8 - size.width }
        let origin = NSPoint(x: x, y: settings.maxY - size.height)
        if panel.frame.origin != origin { panel.setFrameOrigin(origin) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    // The System Settings window, and whether the system's own Accessibility alert is up, which the
    // panel must not cover. Window bounds and owners need no permission. The list measures from the
    // top left of the main screen; AppKit from the bottom left.
    private static func windows() -> (settings: NSRect?, alert: Bool) {
        let settingsApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.systempreferences")
            .first?.processIdentifier
        guard
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[CFString: Any]],
            let mainHeight = NSScreen.screens.first?.frame.height
        else { return (nil, false) }
        let alert = list.contains { $0[kCGWindowOwnerName] as? String == "universalAccessAuthWarn" }
        let settings = list.first { $0[kCGWindowOwnerPID] as? pid_t == settingsApp && $0[kCGWindowLayer] as? Int == 0 }
            .flatMap { $0[kCGWindowBounds] as? NSDictionary }
            .flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) }
            .map { NSRect(x: $0.minX, y: mainHeight - $0.maxY, width: $0.width, height: $0.height) }
        return (settings, alert)
    }
}

private struct SidecarView: View {
    let permissions: Permissions
    let back: @MainActor () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudged = false

    var body: some View {
        let allowed = permissions.canPaste
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            NightHeader(text: "Vocodr setup · paste access")
            Text(allowed ? "All set" : "Switch on Vocodr")
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                    .offset(x: nudged ? -10 : 0)
                    .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                    .accessibilityLabel("Vocodr app icon, drag it into the list")
                Text("**Drag me** into the list if Vocodr is not there.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12).strokeBorder(.secondary.opacity(0.5), style: .init(dash: [4, 3])))
            VStack(alignment: .leading, spacing: 4) {
                Text("1. Find **Vocodr** in the list.")
                Text("2. Turn its switch on. macOS may ask for your password.")
            }
            .font(.callout)
            if !allowed {
                Text("Already on? Switch it off, remove it with **−**, then drag Vocodr back in.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(
                        "Already on? Switch it off, remove it with the minus button, then drag Vocodr back in.")
            }
            HStack(spacing: 8) {
                StatusLight(state: allowed ? .on : .blinking)
                Text(allowed ? "Allowed. You can close System Settings." : "Waiting for the switch…")
                    .font(.callout.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
            Button("Back to Setup", action: back)
                .buttonStyle(.borderedProminent)
        }
        .padding(18)
        .frame(width: 260)
        .background(NightSky())
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.15), lineWidth: 1))
        .tint(Pedal.ember)
        .task {
            guard !reduceMotion else { return }
            for _ in 0..<2 {
                withAnimation(.easeInOut(duration: 0.3)) { nudged = true }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: 0.3)) { nudged = false }
                try? await Task.sleep(for: .milliseconds(450))
            }
        }
    }
}

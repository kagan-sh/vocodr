import AppKit
import SwiftUI
import VocodrCore

/// A floating panel docked beside System Settings while the user turns on Microphone, paste or Screen Recording access.
@MainActor
final class PermissionSidecar {
    enum Kind: Equatable {
        case microphone
        case paste
        case screen

        var listTakesApps: Bool { self != .microphone }
    }

    private static let width: CGFloat = 260
    let kind: Kind
    private let panel: NSPanel
    private let permissions: Permissions
    private var follow: Task<Void, Never>?

    init(kind: Kind, permissions: Permissions, back: @escaping @MainActor () -> Void) {
        self.kind = kind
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
        let host = NSHostingView(rootView: SidecarView(kind: kind, permissions: permissions, back: back))
        host.sizingOptions = [.preferredContentSize]
        panel.contentView = host
    }

    func show() {
        follow?.cancel()
        follow = Task { [weak self] in
            var seen = false
            while !Task.isCancelled, let self {
                let windows = Self.isForeground() ? Self.windows() : (settings: nil, alert: false)
                if let settings = windows.settings, !windows.alert {
                    seen = true
                    dock(beside: settings)
                } else if seen || windows.alert {
                    panel.orderOut(nil)
                }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { break }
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

    private static func isForeground() -> Bool {
        guard let front = NSWorkspace.shared.frontmostApplication else { return false }
        return front.processIdentifier == ProcessInfo.processInfo.processIdentifier
            || front.bundleIdentifier == "com.apple.systempreferences"
    }

    // Reads on-screen System Settings bounds without needing Screen Recording permission.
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
    let kind: PermissionSidecar.Kind
    let permissions: Permissions
    let back: @MainActor () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nudged = false

    var body: some View {
        let palette = SetupPalette(colorScheme: colorScheme)
        let allowed: Bool =
            switch kind {
            case .microphone: permissions.microphone == .allowed
            case .paste: permissions.canPaste
            case .screen: permissions.screenRecording
            }
        let pane: String =
            switch kind {
            case .microphone: "Microphone"
            case .paste:
                SetupState.pastePaneName(macOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
            case .screen: "Screen & System Audio Recording"
            }
        let step: String =
            switch kind {
            case .microphone: "2. Turn its switch on."
            case .paste: "2. Turn its switch on. macOS may ask for your password."
            case .screen: "2. Turn its switch on. Then reopen Vocodr."
            }
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            Text(kind == .microphone ? "VOCODR · MICROPHONE" : "VOCODR · \(pane.uppercased())")
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkSoft)
            Text(allowed ? "All set" : "Switch on Vocodr")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            if kind.listTakesApps { dragHint(palette: palette) }
            VStack(alignment: .leading, spacing: 4) {
                Text("1. Find **Vocodr** in the \(pane) list.")
                Text(step)
            }
            .font(.callout)
            .foregroundStyle(palette.ink)
            if kind.listTakesApps && !allowed {
                Text("Already on? Switch it off, remove it with **-**, then add Vocodr again with **+**.")
                    .font(.caption)
                    .foregroundStyle(palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(
                        "Already on? Switch it off, remove it with the minus button, then add Vocodr again with the plus button."
                    )
            }
            HStack(spacing: 8) {
                Circle()
                    .fill(allowed ? palette.ready : palette.accent)
                    .frame(width: 7, height: 7)
                Text(allowed ? "Allowed. You can close System Settings." : "Waiting for the switch...")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(allowed ? palette.ready : palette.ink)
            }
            .accessibilityElement(children: .combine)
            Button("Back to Setup", action: back)
                .buttonStyle(SetupPrimaryButtonStyle(palette: palette))
        }
        .padding(18)
        .frame(width: 260)
        .background(HatchedPaperBackground(palette: palette))
        .clipShape(shape)
        .overlay(shape.strokeBorder(palette.ruleStrong, lineWidth: 1))
        .tint(palette.accent)
        .task {
            guard kind.listTakesApps, !reduceMotion else { return }
            for _ in 0..<2 {
                withAnimation(.easeInOut(duration: 0.3)) { nudged = true }
                try? await Task.sleep(for: .milliseconds(350))
                withAnimation(.easeInOut(duration: 0.3)) { nudged = false }
                try? await Task.sleep(for: .milliseconds(450))
            }
        }
    }

    private func dragHint(palette: SetupPalette) -> some View {
        HStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 52, height: 52)
                .offset(x: nudged ? -8 : 0)
                .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("**Drag me** into the list, or click **+** and choose Vocodr.")
                    .font(.caption)
                    .foregroundStyle(palette.inkSoft)
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                }
                .buttonStyle(.plain)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.accent)
                .accessibilityLabel("Show Vocodr in Finder")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(palette.ruleStrong, style: .init(dash: [4, 3]))
        )
    }
}

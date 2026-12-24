import AppKit
import SwiftUI
import VocodrCore

struct QuickGuideView: View {
    static let windowID = "quick-guide"

    let preferences: Preferences
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let palette = SetupPalette(colorScheme: colorScheme)
        let items = QuickGuideItem.items(
            talkShortcut: preferences.talkShortcut.label,
            callShortcut: preferences.callShortcut.label
        )
        VStack(alignment: .leading, spacing: 0) {
            SetupCardChrome(palette: palette) {
                Text("QUICK GUIDE")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSoft)
            }
            SetupCardIntro(
                title: "Quick Guide",
                subtitle:
                    "Six essentials for dictation, hands-free calls, agent speech, talk and draw, and the floating square.",
                palette: palette
            )
            ForEach(items) { item in
                SetupHairlineRow(
                    number: item.number,
                    title: item.title,
                    subtitle: item.detail,
                    isReady: false,
                    palette: palette
                ) {
                    EmptyView()
                } action: {
                    if let shortcut = item.shortcut {
                        shortcutBadge(shortcut, palette: palette)
                    }
                }
            }
            footer(palette: palette)
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(width: 540)
        .background(HatchedPaperBackground(palette: palette))
        .background(JoinsActiveSpace(movableByBackground: true))
        .tint(palette.accent)
        .onExitCommand { dismiss() }
        .onDisappear { NSApp.demoteIfNoWindows() }
    }

    private func shortcutBadge(_ label: String, palette: SetupPalette) -> some View {
        Text(label)
            .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(palette.ruleStrong, lineWidth: 1)
            )
            .accessibilityLabel("Shortcut \(label)")
    }

    private func footer(palette: SetupPalette) -> some View {
        HStack(spacing: 12) {
            Text("Open any time from the menu bar.")
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("Open Settings") {
                openWindow.openAndActivate(id: SettingsView.windowID)
            }
            .buttonStyle(SetupOutlineButtonStyle(palette: palette, minWidth: 100))
            Button("Close") { dismiss() }
                .buttonStyle(SetupPrimaryButtonStyle(palette: palette))
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }
}

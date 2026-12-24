import AppKit
import SwiftUI
import VocodrCore

/// One serene hairline card for permissions, models, CLI install, and live voice check.
struct SetupView: View {
    let setup: SetupPresenter
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = SetupPalette(colorScheme: colorScheme)
        let state = setup.state
        VStack(alignment: .leading, spacing: 0) {
            SetupCardChrome(palette: palette) {
                Text(state.progressLabel)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSoft)
                    .accessibilityLabel("\(state.readyCount) of \(state.totalCount) setup items ready")
                Button("Open Settings", systemImage: "gearshape") { setup.openSettings() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkSoft)
                    .help("Open Settings")
            }
            SetupCardIntro(
                title: "Set up Vocodr",
                subtitle: "Everything runs locally on your Mac. Complete each line below to start.",
                palette: palette
            )
            SetupMicrophoneRow(setup: setup, palette: palette)
            SetupPasteRow(setup: setup, palette: palette)
            SetupModelsRow(setup: setup, palette: palette)
            SetupCLIRow(setup: setup, palette: palette)
            SetupLookRow(preferences: setup.preferences, palette: palette)
            SetupVoiceCheckBar(setup: setup, palette: palette)
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(width: 540)
        .background(HatchedPaperBackground(palette: palette))
        .tint(palette.accent)
        .onExitCommand { setup.close() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            setup.permissions.refresh()
            setup.uv.refresh()
        }
        .onChange(of: setup.permissions.microphone) { _, access in
            if access == .allowed {
                setup.startLiveMeter()
            }
        }
        .onChange(of: setup.uv.state) { _, _ in
            setup.completePendingVoiceDownloadIfNeeded()
        }
    }
}

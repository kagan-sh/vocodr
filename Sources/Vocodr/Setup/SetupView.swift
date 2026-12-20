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
            chrome(state: state, palette: palette)
            intro(palette: palette)
            SetupMicrophoneRow(setup: setup, palette: palette)
            SetupPasteRow(setup: setup, palette: palette)
            SetupModelsRow(setup: setup, palette: palette)
            SetupCLIRow(setup: setup, palette: palette)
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
                setup.permissionAllowed(.microphone)
            }
        }
        .onChange(of: setup.permissions.canPaste) { _, allowed in
            if allowed { setup.permissionAllowed(.paste) }
        }
        .onChange(of: setup.uv.state) { _, _ in
            setup.completePendingVoiceDownloadIfNeeded()
        }
    }

    private func chrome(state: SetupState, palette: SetupPalette) -> some View {
        ZStack {
            Text(verbatim: "vocodr")
                .font(.system(size: 15, weight: .heavy))
                .tracking(-0.045 * 15)
                .foregroundStyle(palette.ink)
                .accessibilityLabel("Vocodr")
            HStack(spacing: 10) {
                Spacer()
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
        }
        .frame(height: 44)
        .padding(.horizontal, 20)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.rule).frame(height: 1)
        }
    }

    private func intro(palette: SetupPalette) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Set up Vocodr")
                .font(.system(size: 22, weight: .bold))
                .tracking(-0.03 * 22)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Everything runs locally on your Mac. Complete each line below to start.")
                .font(.system(size: 13))
                .foregroundStyle(palette.inkSoft)
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.rule).frame(height: 1)
        }
    }
}

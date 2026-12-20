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
            microphoneRow(palette: palette)
            pasteRow(palette: palette)
            SetupModelsRow(setup: setup, palette: palette)
            SetupCLIRow(setup: setup, palette: palette)
            SetupVoiceCheckBar(setup: setup, palette: palette)
        }
        .frame(width: 540)
        .background(HatchedPaperBackground(palette: palette))
        .tint(palette.accent)
        .onExitCommand { setup.close() }
        .task {
            await setup.refreshCLI()
            await watchPermissions()
        }
        .onAppear {
            setup.uv.refresh()
            setup.startLiveMeter()
        }
        .onDisappear { setup.stopLiveMeter() }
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
            HStack {
                Spacer()
                Text(state.progressLabel)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSoft)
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

    private func microphoneRow(palette: SetupPalette) -> some View {
        let access = setup.permissions.microphone
        let shortcut = setup.preferences.talkShortcut.label
        let subtitle: String =
            switch access {
            case .allowed:
                if let name = setup.currentMicrophoneName {
                    "\(name) · Listens only when you hold \(shortcut)"
                } else {
                    "Listens only when you hold \(shortcut)"
                }
            case .notAsked:
                "Listens only when you hold \(shortcut). Nothing leaves this Mac."
            case .denied:
                "Turn on Vocodr under Privacy & Security › Microphone."
            }
        return SetupHairlineRow(
            number: SetupItem.microphone.number,
            title: SetupItem.microphone.title,
            subtitle: subtitle,
            isReady: access == .allowed,
            palette: palette
        ) {
            EmptyView()
        } action: {
            switch access {
            case .allowed:
                SetupReadyBadge(label: "Ready", palette: palette)
            case .notAsked:
                Button("Allow") { Task { await setup.allowMicrophone() } }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Allow microphone access")
            case .denied:
                Button("Open Settings") { setup.openMicrophoneSettings() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Open Microphone privacy settings")
            }
        }
    }

    private func pasteRow(palette: SetupPalette) -> some View {
        let allowed = setup.permissions.canPaste
        let pane = SetupState.pastePaneName(
            macOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        let subtitle =
            allowed
            ? "Pastes into any focused chat box and restores your clipboard."
            : "Allow Vocodr in Privacy & Security › \(pane). If already on, toggle off, remove with -, and add back."
        return SetupHairlineRow(
            number: SetupItem.paste.number,
            title: SetupItem.paste.title,
            subtitle: subtitle,
            isReady: allowed,
            palette: palette
        ) {
            EmptyView()
        } action: {
            if allowed {
                SetupReadyBadge(label: "Ready", palette: palette)
            } else {
                Button("Open Settings") { setup.openPasteSettings() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Open \(pane) settings for paste access")
            }
        }
    }

    // Grants change in System Settings without notifying the app, so poll while setup is open.
    private func watchPermissions() async {
        setup.permissions.refresh()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            setup.permissions.refresh()
        }
    }
}

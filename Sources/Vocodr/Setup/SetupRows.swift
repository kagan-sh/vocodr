import AppKit
import SwiftUI
import VocodrCore

struct SetupMicrophoneRow: View {
    let setup: SetupPresenter
    let palette: SetupPalette

    var body: some View {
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
        SetupHairlineRow(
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
}

struct SetupPasteRow: View {
    let setup: SetupPresenter
    let palette: SetupPalette

    var body: some View {
        let allowed = setup.permissions.canPaste
        let pane = SetupState.pastePaneName(
            macOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        let subtitle =
            allowed
            ? "Pastes into any focused chat box and restores your clipboard."
            : "Allow Vocodr in Privacy & Security › \(pane). If already on, toggle off, remove with -, and add back."
        SetupHairlineRow(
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
}

struct SetupModelsRow: View {
    let setup: SetupPresenter
    let palette: SetupPalette

    var body: some View {
        let ready = setup.state.isReady(.models)
        let progress = setup.activeModelsProgress
        let failure = setup.modelsFailure
        SetupHairlineRow(
            number: SetupItem.models.number,
            title: SetupItem.models.title,
            subtitle: subtitle(ready: ready, progress: progress, failure: failure),
            isReady: ready,
            palette: palette
        ) {
            if let progress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Rectangle().fill(palette.rule)
                        Rectangle()
                            .fill(palette.accent)
                            .frame(width: proxy.size.width * progress.clampedFraction)
                    }
                }
                .frame(height: 2)
                .padding(.top, 5)
                .accessibilityLabel("Download progress \(progress.percent) percent")
            } else if let failure {
                Text(failure)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        } action: {
            if ready {
                SetupReadyBadge(label: "Ready", palette: palette)
            } else if progress != nil {
                Button("Cancel") { setup.cancelModelsDownload() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Cancel model download")
            } else {
                Button("Download") { setup.downloadModels() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Download voice and speech models")
            }
        }
        .onChange(of: setup.uv.state) { _, _ in setup.completePendingVoiceDownloadIfNeeded() }
    }

    private func subtitle(ready: Bool, progress: SetupModelsProgress?, failure: String?) -> String {
        if let progress { return progress.detailText }
        let hearing = setup.library.catalog.entry(setup.preferences.hearingModel)
        let voice = setup.library.catalog.entry(setup.preferences.voiceModel)
        let hearingName = hearing?.name ?? "Speech model"
        let voiceName = voice?.name ?? "Voice model"
        if ready { return "\(hearingName) and \(voiceName) ready on this Mac." }
        if failure != nil { return "Download interrupted. Click Download to retry." }
        let missingBytes = [hearing, voice].compactMap(\.self).reduce(Int64(0)) {
            $0
                + (setup.library.isReady($1)
                    ? 0 : setup.library.shelf.downloadSize(of: $1, catalog: setup.library.catalog))
        }
        return missingBytes > 0
            ? "\(hearingName) + \(voiceName) · \(Bytes.text(missingBytes)) local download"
            : "Local speech recognition and natural voice"
    }
}

struct SetupCLIRow: View {
    let setup: SetupPresenter
    let palette: SetupPalette
    @State private var copied = false

    var body: some View {
        let ready = setup.cliInstalledOnPath
        let skillCommand = VoiceSkill.installCommand(cli: setup.cliCommand)
        SetupHairlineRow(
            number: SetupItem.cli.number,
            title: SetupItem.cli.title,
            subtitle: setup.cliMessage ?? "Installs the vocodr command so agents can speak back.",
            isReady: ready,
            palette: palette
        ) {
            HStack(spacing: 8) {
                Text(skillCommand)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(palette.inkSoft)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer(minLength: 4)
                Button(copied ? "Copied" : "Copy") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(skillCommand, forType: .string)
                    copied = true
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(copied ? palette.ready : palette.accent)
                .accessibilityLabel(copied ? "Copied vocodr skill command" : "Copy vocodr skill command")
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(palette.chipBackground, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(palette.rule, lineWidth: 1)
            )
            .padding(.top, 5)
            .onChange(of: skillCommand) { _, _ in copied = false }
        } action: {
            if ready {
                SetupReadyBadge(label: "Installed", palette: palette)
            } else {
                Button("Install CLI") { setup.installCLI() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Install vocodr command line tool")
            }
        }
    }
}

struct SetupVoiceCheckBar: View {
    let setup: SetupPresenter
    let palette: SetupPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let state = setup.state
        let speaking = setup.voice.isSpeaking
        let canTestVoice = setup.voice.phase == .ready
        HStack(spacing: 12) {
            levelHairline(speaking: speaking)
            Text(statusText(state: state, speaking: speaking))
                .font(.system(size: 12))
                .foregroundStyle(palette.inkSoft)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button(speaking ? "Stop" : "Test Voice") {
                if speaking {
                    setup.voice.stop()
                } else {
                    setup.voice.say(Voice.sample, tone: .normal)
                }
            }
            .buttonStyle(SetupOutlineButtonStyle(palette: palette, minWidth: 82))
            .disabled(!speaking && !canTestVoice)
            .opacity(!speaking && !canTestVoice ? 0.45 : 1)

            if !state.lacksEssentials {
                Button("Done") { setup.finish() }
                    .buttonStyle(SetupPrimaryButtonStyle(palette: palette))
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("Not Now") { setup.close(dismissing: true) }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette, minWidth: 74))
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }

    @ViewBuilder
    private func levelHairline(speaking: Bool) -> some View {
        let animated = !reduceMotion && (speaking || setup.micLevel.state == .running)
        if animated {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { _ in
                meterBar(level: currentLevel(speaking: speaking))
            }
        } else {
            meterBar(level: speaking ? 0.65 : 0.14)
        }
    }

    private func meterBar(level: CGFloat) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.rule)
                Capsule()
                    .fill(palette.accent)
                    .frame(width: max(6, proxy.size.width * min(max(level, 0.08), 1)))
            }
        }
        .frame(width: 64, height: 3)
        .accessibilityHidden(true)
    }

    private func currentLevel(speaking: Bool) -> CGFloat {
        if speaking {
            let level = setup.voice.meter.levels.last ?? 0
            return CGFloat(max(0.18, min(1, level * 1.4)))
        }
        if setup.micLevel.state == .running {
            return CGFloat(max(0.1, min(1, setup.micLevel.level * 2.5)))
        }
        return 0.12
    }

    private func statusText(state: SetupState, speaking: Bool) -> String {
        if speaking { return "Speaking: \(setup.voice.speaking?.name ?? "Vocodr") voice check..." }
        if setup.dictation.status.isListening { return "Listening..." }
        if state.isAllReady { return "All set. Hold \(setup.preferences.talkShortcut.label) in any chat box." }
        if !state.lacksEssentials {
            return "Ready to talk. Hold \(setup.preferences.talkShortcut.label) or test voice."
        }
        return "Live check: finish the lines above or test voice."
    }
}

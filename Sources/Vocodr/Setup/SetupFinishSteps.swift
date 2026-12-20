import AppKit
import SwiftUI
import VocodrCore

struct TalkKeyStep: View {
    let setup: SetupPresenter

    var body: some View {
        let shortcut = setup.preferences.talkShortcut
        VStack(alignment: .leading, spacing: 0) {
            StepHeader(
                step: .talkKey, title: "Your talk key",
                lead: "Hold it to talk and let go to paste, or tap to start and tap to stop. "
                    + "Press Esc anytime to cancel listening or stop speech.")
            SetupCard {
                VStack(spacing: 16) {
                    Text(shortcut.label)
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Pedal.navy)
                        .padding(.horizontal, 26)
                        .frame(height: 64)
                        .background(
                            LinearGradient(
                                colors: [Color(hex: 0xF7F3EC), Color(hex: 0xDCD5C8)], startPoint: .top,
                                endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .shadow(color: .black.opacity(0.3), radius: 0, y: 3)
                        .accessibilityLabel("Talk key: \(shortcut.label)")
                    HStack {
                        Text("Pick another:")
                            .foregroundStyle(.secondary)
                        ShortcutRecorder(
                            label: "Talk shortcut",
                            current: shortcut,
                            pause: { setup.dictation.pauseHotkey() },
                            resume: { setup.dictation.resumeHotkey() },
                            rebind: { setup.dictation.rebind(to: $0) })
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
        }
    }
}

/// A real take: the setup window is in front, so the talk key pastes the words into its box.
struct TryItStep: View {
    let setup: SetupPresenter
    @State private var heard = ""
    @FocusState private var focused: Bool

    var body: some View {
        let status = setup.dictation.status
        VStack(alignment: .leading, spacing: 10) {
            StepHeader(
                step: .tryIt, title: "Try it",
                lead: "Hold \(setup.preferences.talkShortcut.label) and say something. Your words land in the box "
                    + "with a short voice cue at the end — that tells your agent to reply out loud for that message only."
            )
            SetupCard {
                VStack(alignment: .leading, spacing: 10) {
                    if let blocker = setup.state.tryItBlocker {
                        SetupStatus(light: .off, title: "Not yet", detail: blocker)
                    } else if status == .loading {
                        SetupStatus(light: .blinking, title: status.text, detail: "Warming up the speech model…")
                    } else {
                        SetupStatus(
                            light: status.isListening ? .on : status == .transcribing ? .blinking : .off,
                            title: status.text, detail: "Hold the key while you talk. Typed messages stay silent.")
                    }
                    TextField("Your words land here", text: $heard, axis: .vertical)
                        .lineLimit(2...4)
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                }
            }
            SetupCard {
                HStack(spacing: 14) {
                    Image(systemName: "speaker.wave.2")
                        .font(.title2)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    switch setup.voice.phase {
                    case .ready:
                        SetupStatus(
                            light: setup.voice.isSpeaking ? .on : .off, title: "Hear the voice",
                            detail: "\(setup.voice.speaking?.name ?? "The voice") says one line.")
                    case .loading:
                        SetupStatus(light: .blinking, title: "Hear the voice", detail: "The voice is getting ready…")
                    case .failed(let reason):
                        SetupStatus(light: .off, title: "No voice yet", detail: reason)
                    }
                    Spacer()
                    Button("Play", systemImage: "play.fill") { setup.voice.say(Voice.sample, tone: .normal) }
                        .disabled(setup.voice.phase != .ready)
                }
            }
        }
        .onAppear { focused = true }
    }
}

struct AgentsStep: View {
    let setup: SetupPresenter
    @State private var cli: String?
    @State private var cliInstalledOnPath = true
    @State private var cliMessage: String?
    @State private var copied = false

    var body: some View {
        let command = VoiceSkill.installCommand(cli: cli ?? "vocodr")
        VStack(alignment: .leading, spacing: 10) {
            StepHeader(
                step: .agents, title: "Let your agents talk back",
                lead: "Any shell-capable agent (Claude Code, Codex, Cursor, OpenCode) speaks back via the pasted "
                    + "voice cue once `vocodr` is installed. Save the skill once for sharper replies.")
            if !cliInstalledOnPath {
                SetupCard {
                    HStack(spacing: 12) {
                        SetupStatus(
                            light: .off, title: "Install the vocodr command",
                            detail: cliMessage ?? "Agents run `vocodr say` to speak back.")
                        Spacer()
                        Button("Install CLI") { installCLI() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            SetupCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(command)
                        .font(.system(.callout, design: .monospaced))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    HStack {
                        Text("Optional for Claude Code · other agents read `vocodr skill` automatically.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(command, forType: .string)
                            copied = true
                        }
                    }
                }
            }
            SetupCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Open Vocodr at login")
                        Text(
                            "Vocodr stays in your menu bar — focus any chat box, hold \(setup.preferences.talkShortcut.label), and press Return."
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Toggle(
                        "Open Vocodr at login",
                        isOn: Binding(
                            get: { setup.loginItem.state == .on || setup.loginItem.state == .needsApproval },
                            set: { setup.loginItem.set($0) })
                    )
                    .toggleStyle(.switch)
                    .labelsHidden()
                }
            }
        }
        .task {
            setup.loginItem.refresh()
            let found = await Self.commandName()
            cli = found
            cliInstalledOnPath = found == "vocodr"
        }
    }

    private func installCLI() {
        let source = Bundle.main.bundleURL.appending(path: "Contents/Helpers/vocodr")
        let files = FileManager.default
        let candidates = [
            URL(filePath: "/opt/homebrew/bin/vocodr"),
            URL(filePath: "/usr/local/bin/vocodr"),
            files.homeDirectoryForCurrentUser.appending(path: ".local/bin/vocodr"),
        ]
        for destination in candidates {
            let folder = destination.deletingLastPathComponent()
            if destination.path.hasPrefix(files.homeDirectoryForCurrentUser.path) {
                try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            guard files.isWritableFile(atPath: folder.path(percentEncoded: false)) else { continue }
            try? files.removeItem(at: destination)
            do {
                try files.createSymbolicLink(at: destination, withDestinationURL: source)
                cli = "vocodr"
                cliInstalledOnPath = true
                cliMessage = nil
                return
            } catch {
                continue
            }
        }
        cliMessage = "Could not link automatically. Link Contents/Helpers/vocodr into your PATH."
    }

    // The app runs with launchd's short PATH, so ask the person's login shell whether it finds
    // `vocodr`; if it does not answer within 3 seconds, or says no, the line names the CLI inside the app.
    private static func commandName() async -> String {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let lookup = Task {
            try await ChildProcess.run(
                URL(filePath: shell), ["-ilc", "command -v vocodr"], output: FileHandle.nullDevice)
        }
        let timeout = Task {
            try await Task.sleep(for: .seconds(3))
            lookup.cancel()
        }
        defer { timeout.cancel() }
        if (try? await lookup.value) == 0 { return "vocodr" }
        return Bundle.main.bundleURL.appending(path: "Contents/Helpers/vocodr").path(percentEncoded: false)
    }
}

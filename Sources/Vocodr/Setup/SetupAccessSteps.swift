import SwiftUI
import VocodrCore

struct WelcomeStep: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepHeader(
                step: .welcome, title: "Talk to any agent. Hear it talk back.",
                lead: "Vocodr lives in your menu bar. Click any agent's chat box, hold a key, and speak — "
                    + "Vocodr pastes your words with a short cue so your agent answers out loud. "
                    + "Typed messages stay silent.")
            SetupCard {
                VStack(spacing: 10) {
                    HStack(spacing: 0) {
                        stage("You talk", "mic")
                        wire
                        stage("Text + cue", "text.alignleft")
                        wire
                        stage("Any agent", "text.bubble")
                        wire
                        stage("Voice back", "speaker.wave.2")
                    }
                    UnevenRoundedRectangle(bottomLeadingRadius: 16, bottomTrailingRadius: 16)
                        .stroke(Pedal.emberGradient, lineWidth: 3)
                        .mask(Rectangle().padding(.top, 3))
                        .frame(height: 16)
                        .padding(.horizontal, 36)
                    Text("and round again")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "You talk, Vocodr turns it into text for any agent, and the agent's answer comes back as voice.")
        }
    }

    private func stage(_ title: String, _ symbol: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.title2)
                .frame(width: 50, height: 50)
                .background(.quaternary, in: Circle())
            Text(title)
                .font(.caption.weight(.semibold))
        }
        .frame(width: 84)
    }

    private var wire: some View {
        Image(systemName: "arrow.right")
            .font(.headline)
            .foregroundStyle(Pedal.ember)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 20)
    }
}

struct MicrophoneStep: View {
    let setup: SetupPresenter

    var body: some View {
        let access = setup.permissions.microphone
        VStack(alignment: .leading, spacing: 0) {
            StepHeader(
                step: .microphone, title: "Let Vocodr hear you",
                lead: "It listens only while you hold the talk key. Nothing you say leaves this Mac.")
            SetupCard {
                HStack(spacing: 14) {
                    Image(systemName: "mic")
                        .font(.title2)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    switch access {
                    case .allowed:
                        SetupStatus(light: .on, title: "Allowed", detail: "Vocodr can hear you.")
                    case .notAsked:
                        SetupStatus(light: .off, title: "Not asked yet", detail: "macOS asks you once.")
                        Spacer()
                        Button("Allow Microphone…") { Task { await setup.allowMicrophone() } }
                            .buttonStyle(.borderedProminent)
                    case .denied:
                        SetupStatus(
                            light: .off, title: "Turned off",
                            detail: "Turn on Vocodr under Privacy & Security › Microphone. This page sees the change.")
                        Spacer()
                        Button("Open Privacy Settings") { setup.openMicrophoneSettings() }
                    }
                }
            }
        }
    }
}

struct PasteStep: View {
    let setup: SetupPresenter

    var body: some View {
        let pane = SetupState.pastePaneName(
            macOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
        VStack(alignment: .leading, spacing: 12) {
            StepHeader(
                step: .paste, title: "Let Vocodr paste for you",
                lead: "To paste your words into the app you are using, Vocodr presses ⌘V for you. "
                    + "macOS calls this \(pane) under Privacy & Security — Vocodr only uses it to paste.")
            SetupCard {
                HStack(spacing: 14) {
                    Image(systemName: "hand.raised")
                        .font(.title2)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    if setup.permissions.canPaste {
                        SetupStatus(light: .on, title: "Allowed", detail: "No restart needed.")
                    } else {
                        SetupStatus(
                            light: .blinking, title: "Waiting for you",
                            detail: "Turn on Vocodr in the list. A small helper sits next to System Settings.")
                        Spacer()
                        Button("Open System Settings") { setup.openPasteSettings() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            if !setup.permissions.canPaste {
                Text("Without it, Vocodr hears you but cannot put the words anywhere.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

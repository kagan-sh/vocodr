import AppKit
import SwiftUI
import VocodrCore

/// The setup window: the steps as a chain of patch jacks on the left, the current step on the right.
/// It follows the system's light or dark look.
struct SetupView: View {
    let setup: SetupPresenter

    var body: some View {
        let step = setup.preferences.setupStep
        HStack(spacing: 0) {
            SetupRail(state: setup.state, current: step) { setup.preferences.setupStep = $0 }
                .frame(width: 190)
                .background(NightSky(depth: .sidebar))
            VStack(alignment: .leading, spacing: 0) {
                page(step)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                footer(step)
            }
            .padding(.horizontal, 36)
            .padding(.top, 40)
            .padding(.bottom, 18)
            .background(NightSky())
        }
        .frame(width: 720, height: 520)
        .tint(Pedal.ember)
        .onExitCommand { setup.close() }
        .task(id: step) { await watchPermissions(on: step) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            setup.permissions.refresh()
        }
        .onChange(of: setup.permissions.canPaste) { _, allowed in
            if allowed { setup.pasteAllowed() }
        }
    }

    @ViewBuilder
    private func page(_ step: SetupStep) -> some View {
        switch step {
        case .welcome: WelcomeStep()
        case .microphone: MicrophoneStep(setup: setup)
        case .paste: PasteStep(setup: setup)
        case .models: ModelsStep(setup: setup)
        case .talkKey: TalkKeyStep(setup: setup)
        case .tryIt: TryItStep(setup: setup)
        case .agents: AgentsStep(setup: setup)
        }
    }

    private func footer(_ step: SetupStep) -> some View {
        HStack(spacing: 10) {
            if let previous = step.previous {
                Button("Back", systemImage: "chevron.left") { setup.preferences.setupStep = previous }
                    .buttonStyle(.borderless)
                    .keyboardShortcut("[", modifiers: .command)
            }
            Text("Esc closes · picks up here next time")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            switch step {
            case .welcome:
                Button("Not Now") { setup.close(dismissing: true) }
                Button("Start") { move(from: step) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            case .agents:
                Button("Done") { setup.finish() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            default:
                let waiting = step.checksTheMac && !setup.state.isDone(step, current: step)
                if waiting {
                    Button("Skip for Now") { move(from: step) }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Continue") { move(from: step) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(.top, 12)
        .overlay(alignment: .top) { Divider() }
    }

    private func move(from step: SetupStep) {
        if let next = step.next { setup.preferences.setupStep = next }
    }

    // Grants change in System Settings without a word to the app: check twice a second while a
    // permission step shows, once on any other.
    private func watchPermissions(on step: SetupStep) async {
        setup.permissions.refresh()
        guard step == .microphone || step == .paste else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            setup.permissions.refresh()
        }
    }
}

private struct SetupRail: View {
    let state: SetupState
    let current: SetupStep
    let go: (SetupStep) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Wordmark(size: 22)
                .padding(.bottom, 16)
            ForEach(SetupStep.allCases, id: \.self) { step in
                let done = state.isDone(step, current: current)
                Button {
                    go(step)
                } label: {
                    HStack(spacing: 10) {
                        PatchJack(isInUse: step == current, isAvailable: done || step == current)
                        Text(step.title)
                            .fontWeight(step == current ? .semibold : .regular)
                            .foregroundStyle(step == current ? .primary : .secondary)
                        Spacer()
                        if done {
                            Image(systemName: "checkmark")
                                .font(.caption.bold())
                                .foregroundStyle(Pedal.ember)
                        }
                    }
                    .frame(height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(
                    "Step \(step.rawValue + 1) of \(SetupStep.allCases.count), \(step.title)\(done ? ", done" : "")"
                )
                .accessibilityAddTraits(step == current ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.top, 44)
        .padding(.horizontal, 18)
    }
}

/// A step's title block: which step, what it is for in one line.
struct StepHeader: View {
    let step: SetupStep
    let title: String
    let lead: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            NightHeader(
                text: step == .welcome
                    ? "Setup · about 2 minutes" : "Step \(step.rawValue) of \(SetupStep.allCases.count - 1)")
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .accessibilityAddTraits(.isHeader)
            Text(lead)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 18)
    }
}

/// A rounded card on the night sky.
struct SetupCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.separator))
    }
}

/// The pedal lamp beside a short status and its detail, read by VoiceOver as one line.
struct SetupStatus: View {
    let light: StatusLight.State
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                StatusLight(state: light)
                Text(title).fontWeight(.semibold)
            }
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

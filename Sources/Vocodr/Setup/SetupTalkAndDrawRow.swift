import SwiftUI
import VocodrCore

struct SetupTalkAndDrawRow: View {
    let setup: SetupPresenter
    let palette: SetupPalette

    var body: some View {
        let state = setup.state.talkAndDraw
        let shortcut = Shortcut.draw.label
        SetupHairlineRow(
            number: SetupItem.talkAndDraw.number,
            title: SetupItem.talkAndDraw.title,
            marker: "Optional",
            subtitle:
                "Draw on screen with \(shortcut) while you talk. Photos go to the agent and may reach its model provider. Needs Screen Recording.",
            isReady: state == .ready,
            palette: palette
        ) {
            if state == .needsScreenRecording {
                Text("Turn on Vocodr in Screen & System Audio Recording, then reopen Vocodr if needed.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .accessibilityLabel(
                        "Screen Recording is off. Turn on Vocodr in Screen and System Audio Recording, then reopen Vocodr if needed."
                    )
            }
        } action: {
            switch state {
            case .off:
                Button("Turn On") { setup.turnOnTalkAndDraw() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Turn on talk and draw and ask for Screen Recording")
            case .needsScreenRecording:
                Button("Open Settings") { setup.openScreenRecordingSettings() }
                    .buttonStyle(SetupOutlineButtonStyle(palette: palette))
                    .accessibilityLabel("Open Screen & System Audio Recording settings")
            case .ready:
                SetupReadyBadge(label: "Ready", palette: palette)
                    .accessibilityLabel("Talk and draw ready")
            }
        }
    }
}

import SwiftUI
import VocodrCore

/// The Voice page header: an enamel pedal with the status light and three knobs, VOICE, QUALITY and PACE.
struct PedalDeck: View {
    let voice: Voice
    let preferences: Preferences
    let library: ModelLibrary

    var body: some View {
        let voices = library.catalog.entries(of: .voice).filter(library.isReady)
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                StatusLight(state: light)
                Silkscreen(text: "On")
                Spacer()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lightLabel)
            HStack(alignment: .top, spacing: 28) {
                KnobControl(
                    label: "Voice", choices: voices.map(\.name),
                    selection: Binding(
                        get: {
                            voices.firstIndex { $0.id == preferences.voiceModel } ?? voices.firstIndex {
                                $0 == voice.speaking
                            } ?? 0
                        },
                        set: { if voices.indices.contains($0) { voice.use(voices[$0].id) } }
                    )
                )
                .disabled(voices.count < 2)
                qualityKnob
                KnobControl(
                    label: "Pace", choices: Pace.allCases.map(\.label),
                    selection: Binding(
                        get: { Pace.allCases.firstIndex(of: preferences.pace) ?? 0 },
                        set: { voice.use(pace: Pace.allCases[$0]) }
                    )
                )
            }
            .frame(maxWidth: .infinity)
            HStack {
                Spacer()
                Wordmark(size: 15, surface: .enamel)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(Enamel())
        .overlay { screws }
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.25), lineWidth: 1))
        .shadow(color: Color(hex: 0x3A1206).opacity(0.3), radius: 6, y: 3)
    }

    @ViewBuilder
    private var qualityKnob: some View {
        let steps = Preferences.voiceStepChoices
        let adjustable = voice.speaking?.qualitySteps == true
        KnobControl(
            label: "Quality", choices: adjustable ? steps.map { "\($0) steps" } : ["Fixed"],
            selection: Binding(
                get: { adjustable ? steps.firstIndex(of: preferences.voiceSteps) ?? 0 : 0 },
                set: { if adjustable { preferences.voiceSteps = steps[$0] } }
            )
        )
        .disabled(!adjustable)
    }

    private var light: StatusLight.State {
        switch voice.phase {
        case .ready: .on
        case .loading: .blinking
        case .failed: .off
        }
    }

    private var lightLabel: String {
        switch voice.phase {
        case .ready: "Voice on"
        case .loading: "Voice loading"
        case .failed: "Voice off"
        }
    }

    private var screws: some View {
        GeometryReader { proxy in
            ForEach(0..<4) { corner in
                Screw()
                    .position(
                        x: corner % 2 == 0 ? 9 : proxy.size.width - 9,
                        y: corner < 2 ? 9 : proxy.size.height - 9
                    )
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Screw: View {
    var body: some View {
        ZStack {
            Circle().fill(
                RadialGradient(
                    colors: [Color(hex: 0xE6E3DD), Color(hex: 0x6B6A68)], center: UnitPoint(x: 0.35, y: 0.3),
                    startRadius: 0, endRadius: 6)
            )
            Capsule().fill(Pedal.navy.opacity(0.7)).frame(width: 6, height: 1.4).rotationEffect(.degrees(35))
        }
        .frame(width: 8, height: 8)
        .shadow(color: .black.opacity(0.3), radius: 0.5, y: 0.5)
    }
}

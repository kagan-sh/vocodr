import CappuccinoCore
import SwiftUI

/// The Liquid Glass pill: one capsule that changes shape between listening, working and speaking.
struct PillView: View {
    static let amber = Color(red: 0xD9 / 255, green: 0xA0 / 255, blue: 0x66 / 255)

    let presenter: PillPresenter
    let dictation: Dictation
    let voice: Voice
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    var body: some View {
        GlassEffectContainer {
            if presenter.pill != .idle {
                content
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .frame(minWidth: 44, minHeight: 44)
                    .glassEffect(.regular, in: .capsule)
                    .glassEffectID("pill", in: glass)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.15), value: presenter.pill)
    }

    @ViewBuilder
    private var content: some View {
        switch presenter.pill {
        case .idle:
            EmptyView()
        case .listening:
            HStack(spacing: 10) {
                Wave(meter: dictation.meter, tint: .primary)
                Text(dictation.transcript.text.isEmpty ? "Listening…" : dictation.transcript.text)
                    .lineLimit(1)
                    .truncationMode(.head)
                    .contentTransition(.opacity)
            }
            .accessibilityElement(children: .combine)
        case .working:
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Transcribing")
        case .speaking:
            HStack(spacing: 10) {
                Wave(meter: voice.meter, tint: Self.amber)
                Text("esc to stop")
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Speaking. Press Escape to stop.")
        case .message(let message):
            Label(message, systemImage: "exclamationmark.circle")
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Bars from a level meter, newest on the right. Still, as a symbol, with Reduce Motion on.
private struct Wave: View {
    let meter: LevelMeter
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Image(systemName: "waveform")
                    .foregroundStyle(tint)
            } else {
                HStack(spacing: 2) {
                    ForEach(Array(meter.levels.enumerated()), id: \.offset) { _, level in
                        Capsule()
                            .fill(tint)
                            .frame(width: 2.5, height: 3 + CGFloat(level) * 19)
                    }
                }
                .frame(height: 22)
                .animation(.linear(duration: 0.08), value: meter.levels)
            }
        }
        .accessibilityHidden(true)
    }
}

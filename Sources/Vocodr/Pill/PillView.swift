import SwiftUI
import VocodrCore

/// The pill: one capsule that changes shape and finish. Listening is ember enamel with a rocking knob,
/// speaking is night blue with an ember wave; transcribing and messages stay Liquid Glass.
struct PillView: View {
    static let inset: CGFloat = 12
    let presenter: PillPresenter
    let dictation: Dictation
    let voice: Voice
    let annotation: AnnotationSession
    let preferences: Preferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var glass

    var body: some View {
        let shown = presenter.displayedPill
        let status = annotation.status
        GlassEffectContainer {
            if shown != .idle {
                content(for: shown, status: status, talkAndDraw: preferences.talkAndDraw)
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .frame(minWidth: 44, minHeight: 44)
                    .background { finish(for: shown) }
                    .glassEffect(isGlass(shown) ? .regular : .identity, in: .capsule)
                    .glassEffectID("pill", in: glass)
                    .shadow(color: .black.opacity(isGlass(shown) ? 0 : 0.25), radius: 10, y: 4)
                    .onGeometryChange(for: CGSize.self) { proxy in
                        CGSize(width: proxy.size.width.rounded(), height: proxy.size.height.rounded())
                    } action: { size in
                        presenter.pillDidResize(to: size)
                    }
            }
        }
        .padding(Self.inset)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .animation(
            reduceMotion || !presenter.morphs ? nil : .snappy(duration: 0.22, extraBounce: 0.06),
            value: shown)
    }

    private func isGlass(_ pill: Pill) -> Bool {
        switch pill {
        case .listening, .speaking, .call, .sending: false
        case .idle, .working, .message: true
        }
    }

    @ViewBuilder
    private func finish(for pill: Pill) -> some View {
        switch pill {
        case .listening:
            Enamel()
                .clipShape(.capsule)
                .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.75))
        case .speaking, .sending:
            let border: Color =
                if case .speaking(let state) = pill, let hex = state.speaker.resolvedColor {
                    Color(hex: hex.liftedForDarkSurface.rgb).opacity(0.45)
                } else {
                    .white.opacity(0.12)
                }
            Capsule()
                .fill(
                    LinearGradient(colors: [Color(hex: 0x1C2338), Pedal.deepNavy], startPoint: .top, endPoint: .bottom)
                )
                .overlay(Capsule().strokeBorder(border, lineWidth: 0.75))
        case .call:
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(hex: 0x10352A), Color(hex: 0x0B241D)], startPoint: .top, endPoint: .bottom)
                )
                .overlay(Capsule().strokeBorder(Color(hex: 0x34B37E).opacity(0.6), lineWidth: 0.75))
        case .idle, .working, .message:
            EmptyView()
        }
    }

    @ViewBuilder
    private func content(for pill: Pill, status: AnnotationStatus, talkAndDraw: Bool) -> some View {
        switch pill {
        case .idle:
            EmptyView()
        case .listening(let mode):
            ListeningContent(
                mode: mode, meter: dictation.meter, transcript: dictation.transcript, annotation: status,
                talkAndDraw: talkAndDraw)
        case .working(let mode):
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                if mode == .dub {
                    Text("Dubbing…")
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(mode == .dub ? "Dubbing" : "Transcribing")
        case .speaking(let state):
            SpeakingContent(state: state, meter: voice.meter, announcement: pill.announcement)
        case .call(let phase, let notice, let lock, let speaking):
            CallContent(
                phase: phase, notice: notice, lock: lock, speaking: speaking,
                meter: phase == .speaking ? voice.meter : dictation.meter,
                announcement: pill.announcement, annotation: status)
        case .sending(let left):
            HStack(spacing: 10) {
                CountdownRing(left: left)
                Text("Sending")
                    .foregroundStyle(Pedal.cream)
                EscKey()
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(pill.label ?? "")
        case .message(let message):
            Label(message, systemImage: "exclamationmark.circle")
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct ListeningContent: View {
    let mode: OutputMode
    let meter: LevelMeter
    let transcript: LiveTranscript
    let annotation: AnnotationStatus
    let talkAndDraw: Bool

    var body: some View {
        HStack(spacing: 10) {
            RockingKnob()
            Wave(meter: meter, tint: Pedal.navy)
            Text(transcript.text.isEmpty ? "Listening…" : transcript.text)
                .foregroundStyle(Pedal.navy)
                .lineLimit(1)
                .truncationMode(.head)
                .contentTransition(.opacity)
            if mode == .dub {
                AnnotationBadge(label: "Dub", systemImage: "waveform", style: .chip)
            }
            if annotation.isDrawing {
                AnnotationBadge(label: AnnotationText.draw, systemImage: "pencil.tip", style: .chip)
            }
            if let photos = annotation.photoLabel {
                Text(photos)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Pedal.navy)
                    .fixedSize()
                if let undo = annotation.undoLabel {
                    Text(undo)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Pedal.navy.opacity(0.75))
                        .fixedSize()
                }
            }
            if transcript.text.isEmpty, mode == .text {
                Text(talkAndDraw ? "tab · dub · \(AnnotationText.drawHint)" : "tab · dub")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Pedal.navy)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SpeakingContent: View {
    let state: SpeakingState
    let meter: LevelMeter
    let announcement: String?

    var body: some View {
        let accent = state.speaker.resolvedColor.map { Color(hex: $0.liftedForDarkSurface.rgb) } ?? Pedal.ember
        HStack(spacing: 10) {
            Wave(meter: meter, tint: accent)
            if let name = state.speaker.from {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent)
                        .frame(width: 7, height: 7)
                    Text(name)
                        .foregroundStyle(Pedal.cream)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(accent.opacity(0.16), in: Capsule())
                .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 0.75))
            } else {
                Text("Speaking")
                    .foregroundStyle(Pedal.cream)
                    .fixedSize()
            }
            if state.queued > 0 {
                Text("+\(state.queued)")
                    .font(.caption.bold().monospacedDigit())
                    .foregroundStyle(Pedal.cream)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.white.opacity(0.12), in: Capsule())
            }
            Text(state.queued > 0 ? "esc skip · 2x stop" : "esc to stop")
                .foregroundStyle(Pedal.dim)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(announcement ?? "Speaking")
    }
}

struct EscKey: View {
    var body: some View {
        Text("esc")
            .font(.caption.weight(.semibold))
            .foregroundStyle(Pedal.dim)
            .padding(.horizontal, 5)
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Pedal.dim.opacity(0.6), lineWidth: 0.75))
    }
}

// The small black knob at the left of the listening pill, rocking between two ticks. It turns as a
// whole, so the knob is not drawn again each frame. Still with Reduce Motion on.
private struct RockingKnob: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rocked = false

    var body: some View {
        ChickenHeadView(angle: 0)
            .frame(width: 24, height: 24)
            .drawingGroup()
            .rotationEffect(.degrees(rocked ? 27 : -27))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: rocked)
            .onAppear { rocked = !reduceMotion }
            .onChange(of: reduceMotion) { rocked = !reduceMotion }
    }
}

private struct CountdownRing: View {
    let left: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filled = 1.0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Pedal.cream.opacity(0.15), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: reduceMotion ? 1 : filled)
                .stroke(Pedal.ember, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(left)")
                .font(.callout.weight(.bold).monospacedDigit())
                .foregroundStyle(Pedal.cream)
                .contentTransition(reduceMotion ? .identity : .numericText(countsDown: true))
        }
        .frame(width: 24, height: 24)
        .onAppear(perform: drain)
        .onChange(of: left, drain)
    }

    private func drain() {
        guard !reduceMotion else { return }
        withAnimation(.linear(duration: 1)) { filled = Double(left - 1) / Double(SendCountdown.seconds) }
    }
}

// Bars from a level meter, newest on the right. Still, as a symbol, with Reduce Motion on.
struct Wave: View {
    let meter: LevelMeter
    let tint: Color
    var bars = LevelMeter.length
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                Image(systemName: "waveform")
                    .foregroundStyle(tint)
            } else {
                Canvas { context, size in
                    let levels = Array(meter.levels.suffix(bars))
                    let barWidth: CGFloat = 2.5
                    let spacing: CGFloat = 2
                    for index in levels.indices {
                        let height = 3 + CGFloat(levels[index]) * 19
                        let x = CGFloat(index) * (barWidth + spacing)
                        let rect = CGRect(x: x, y: (size.height - height) / 2, width: barWidth, height: height)
                        context.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2), with: .color(tint))
                    }
                }
                .frame(width: CGFloat(bars) * 4.5 - 2, height: 22)
            }
        }
        .accessibilityHidden(true)
    }
}

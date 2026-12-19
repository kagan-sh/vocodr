import SwiftUI

/// A chrome patch jack: the hole a model plugs into. An ember ring says the model is in use; a jack
/// with nothing to plug in is faint.
struct PatchJack: View {
    let isInUse: Bool
    let isAvailable: Bool

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    AngularGradient(
                        colors: [
                            Color(hex: 0xF4F2EE), Color(hex: 0x8C8E94), Color(hex: 0xDADBDF), Color(hex: 0x6C6E74),
                            Color(hex: 0xF4F2EE),
                        ],
                        center: .center
                    ))
            Circle()
                .strokeBorder(
                    isInUse ? AnyShapeStyle(Pedal.emberGradient) : AnyShapeStyle(.black.opacity(0.25)),
                    lineWidth: isInUse ? 2.5 : 0.8)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(hex: 0x05070C), Pedal.navy], center: .center, startRadius: 0, endRadius: 5)
                )
                .frame(width: 9, height: 9)
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.6))
        }
        .frame(width: 22, height: 22)
        .shadow(
            color: isInUse ? Pedal.ember.opacity(0.6) : .black.opacity(0.2), radius: isInUse ? 3 : 1,
            y: isInUse ? 0 : 0.5
        )
        .opacity(isAvailable ? 1 : 0.45)
        .accessibilityHidden(true)
    }
}

/// A download as a patch cable filling from the left, with its plug at the front.
struct CableProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        let fraction = min(max(configuration.fractionCompleted ?? 0, 0), 1)
        VStack(alignment: .trailing, spacing: 2) {
            GeometryReader { proxy in
                let filled = max(proxy.size.width * fraction, 6)
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(Pedal.emberGradient).frame(width: filled)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(
                            LinearGradient(
                                colors: [Color(hex: 0xF4F2EE), Color(hex: 0x8C8E94)], startPoint: .top,
                                endPoint: .bottom)
                        )
                        .frame(width: 7, height: 10)
                        .offset(x: filled - 4)
                }
            }
            .frame(height: 10)
            configuration.currentValueLabel
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

/// A small silkscreened tag, like "IN USE".
struct PedalTag: View {
    let text: String

    var body: some View {
        Silkscreen(text: text)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(Pedal.emberGradient))
    }
}

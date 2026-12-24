import SwiftUI
import VocodrCore

struct SetupLookRow: View {
    @Bindable var preferences: Preferences
    let palette: SetupPalette

    var body: some View {
        SetupHairlineRow(
            number: "06",
            title: "How Vocodr looks",
            subtitle: "Pick the pill or the floating square. You can change it later in Settings.",
            isReady: false,
            palette: palette
        ) {
            Picker("Vocodr appearance", selection: $preferences.look) {
                ForEach(Look.allCases, id: \.self) { look in
                    HStack(alignment: .center, spacing: 10) {
                        LookStill(look: look, palette: palette)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(look.title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.ink)
                            Text(look.sentence)
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkSoft)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tag(look)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(look.title). \(look.sentence)")
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .padding(.top, 6)
        } action: {
            EmptyView()
        }
    }
}

private struct LookStill: View {
    let look: Look
    let palette: SetupPalette

    var body: some View {
        ZStack {
            switch look {
            case .pill:
                Capsule()
                    .fill(Pedal.ember)
                    .overlay(Capsule().strokeBorder(palette.ink.opacity(0.2), lineWidth: 1))
                    .frame(width: 58, height: 24)
                    .overlay {
                        HStack(alignment: .center, spacing: 3) {
                            Capsule().fill(Pedal.cream).frame(width: 2.5, height: 8)
                            Capsule().fill(Pedal.cream).frame(width: 2.5, height: 14)
                            Capsule().fill(Pedal.cream).frame(width: 2.5, height: 10)
                        }
                    }
            case .square:
                HStack(spacing: -2) {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Pedal.ember)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(palette.ink.opacity(0.2), lineWidth: 1)
                        )
                        .overlay {
                            ZStack {
                                Circle().fill(Pedal.deepNavy).frame(width: 16, height: 16)
                                HStack(spacing: 3) {
                                    Circle().fill(Pedal.cream).frame(width: 2.5, height: 2.5)
                                    Circle().fill(Pedal.cream).frame(width: 2.5, height: 2.5)
                                }
                            }
                        }
                        .frame(width: 32, height: 30)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(palette.ink)
                        .overlay(
                            VStack(spacing: 2) {
                                Capsule().fill(palette.background).frame(width: 7, height: 1.5)
                                Capsule().fill(palette.background).frame(width: 5, height: 1.5)
                            }
                        )
                        .frame(width: 14, height: 12)
                }
            }
        }
        .frame(width: 64, height: 38)
        .accessibilityHidden(true)
    }
}

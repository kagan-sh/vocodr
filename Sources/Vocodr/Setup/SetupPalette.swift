import SwiftUI

struct SetupPalette {
    let isDark: Bool
    init(colorScheme: ColorScheme) { isDark = colorScheme == .dark }

    var background: Color { isDark ? Pedal.deepNavy : Color(hex: 0xF4EFE5) }
    var hatch: Color { isDark ? Pedal.cream.opacity(0.026) : Pedal.navy.opacity(0.026) }
    var ink: Color { isDark ? Pedal.cream : Pedal.navy }
    var inkSoft: Color { isDark ? Color(hex: 0x8F98AC) : Color(hex: 0x565F73) }
    var rule: Color { isDark ? Pedal.cream.opacity(0.13) : Pedal.navy.opacity(0.14) }
    var ruleStrong: Color { isDark ? Pedal.cream.opacity(0.26) : Pedal.navy.opacity(0.28) }
    var rowHover: Color { isDark ? Pedal.cream.opacity(0.04) : Pedal.navy.opacity(0.04) }
    var chipBackground: Color { isDark ? Pedal.cream.opacity(0.05) : Pedal.navy.opacity(0.05) }
    var accent: Color { isDark ? Pedal.ember : Pedal.inkEmber }
    var ready: Color { isDark ? Color(hex: 0x38C98A) : Color(hex: 0x106B47) }
    var primaryButtonBackground: Color { isDark ? Pedal.cream : Pedal.navy }
    var primaryButtonForeground: Color { isDark ? Pedal.navy : Color(hex: 0xFAF7F1) }
}

struct HatchedPaperBackground: View {
    let palette: SetupPalette

    var body: some View {
        ZStack {
            palette.background
            Canvas { context, size in
                var path = Path()
                for offset in stride(from: -size.height, to: size.width + size.height, by: 11) {
                    path.move(to: CGPoint(x: offset, y: 0))
                    path.addLine(to: CGPoint(x: offset + size.height, y: size.height))
                }
                context.stroke(path, with: .color(palette.hatch), lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .ignoresSafeArea()
    }
}

struct SetupCardChrome<Trailing: View>: View {
    let palette: SetupPalette
    @ViewBuilder let trailing: Trailing

    var body: some View {
        ZStack {
            Text(verbatim: "vocodr")
                .font(.system(size: 15, weight: .heavy))
                .tracking(-0.045 * 15)
                .foregroundStyle(palette.ink)
                .accessibilityLabel("Vocodr")
            HStack(spacing: 10) {
                Spacer()
                trailing
            }
        }
        .frame(height: 44)
        .padding(.horizontal, 20)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.rule).frame(height: 1)
        }
    }
}

struct SetupCardIntro: View {
    let title: String
    let subtitle: String
    let palette: SetupPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.system(size: 22, weight: .bold))
                .tracking(-0.03 * 22)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(palette.inkSoft)
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.rule).frame(height: 1)
        }
    }
}

struct SetupHairlineRow<Detail: View, Action: View>: View {
    let number: String
    let title: String
    var marker: String? = nil
    let subtitle: String
    let isReady: Bool
    let palette: SetupPalette
    @ViewBuilder let detail: Detail
    @ViewBuilder let action: Action

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Text(number)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(isReady ? palette.ready : palette.inkSoft)
                .frame(width: 24, alignment: .leading)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.ink)
                    if let marker {
                        Text(marker)
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .textCase(.uppercase)
                            .foregroundStyle(palette.inkSoft)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(
                                palette.chipBackground, in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(palette.rule, lineWidth: 1)
                            )
                            .accessibilityLabel(marker)
                    }
                }
                .accessibilityElement(children: .combine)
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            action
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 15)
        .overlay(alignment: .bottom) { Rectangle().fill(palette.rule).frame(height: 1) }
    }
}

struct SetupReadyBadge: View {
    let label: String
    let palette: SetupPalette

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(palette.ready).frame(width: 7, height: 7)
                .shadow(color: palette.ready.opacity(0.65), radius: 4)
            Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.ready)
        }
        .frame(minWidth: 88, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }
}

struct SetupOutlineButtonStyle: ButtonStyle {
    let palette: SetupPalette
    var minWidth: CGFloat = 88

    func makeBody(configuration: Configuration) -> some View {
        OutlineButtonBody(configuration: configuration, palette: palette, minWidth: minWidth)
    }
}

private struct OutlineButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let palette: SetupPalette
    let minWidth: CGFloat
    @State private var isHovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minWidth: minWidth)
            .background(shape.fill(configuration.isPressed || isHovering ? palette.rowHover : .clear))
            .overlay(shape.strokeBorder(isHovering ? palette.ink : palette.ruleStrong, lineWidth: 1))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .onHover { isHovering = $0 }
    }
}

struct SetupPrimaryButtonStyle: ButtonStyle {
    let palette: SetupPalette

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(palette.primaryButtonForeground)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .background(palette.primaryButtonBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

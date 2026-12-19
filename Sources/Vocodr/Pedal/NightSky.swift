import SwiftUI

/// kagan's night behind the Settings window: deep navy, film grain and a faint etched hatch, like a
/// woodcut sky. In light mode it is cream paper with navy hatch. Increase Contrast leaves the plain color.
struct NightSky: View {
    enum Depth {
        case window
        case sidebar
    }

    var depth = Depth.window
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            if contrast != .increased {
                Grain().opacity(colorScheme == .dark ? 0.5 : 0.25)
                Canvas { context, size in
                    var hatch = Path()
                    var x = -size.height
                    while x < size.width {
                        hatch.move(to: CGPoint(x: x, y: size.height))
                        hatch.addLine(to: CGPoint(x: x + size.height, y: 0))
                        x += 9
                    }
                    context.stroke(hatch, with: .color(ink.opacity(0.035)), lineWidth: 0.5)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var ink: Color {
        colorScheme == .dark ? Pedal.cream : Pedal.navy
    }

    private var colors: [Color] {
        switch (depth, colorScheme == .dark) {
        case (.window, true): [Pedal.deepNavy, Color(hex: 0x0B0F1A)]
        case (.sidebar, true): [Color(hex: 0x0C1120), Color(hex: 0x070A13)]
        case (.window, false): [Color(hex: 0xF4EFE5), Color(hex: 0xE9E2D4)]
        case (.sidebar, false): [Color(hex: 0xE6DECE), Color(hex: 0xDDD4C2)]
        }
    }
}

/// A section title in the silkscreen style: small caps, tracked, cream (navy in light mode) at 60 percent.
struct NightHeader: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(1.6)
            .foregroundStyle((colorScheme == .dark ? Pedal.cream : Pedal.navy).opacity(0.6))
            .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    /// The grouped Form on the night: no gray behind it.
    func nightForm() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(NightSky())
    }
}

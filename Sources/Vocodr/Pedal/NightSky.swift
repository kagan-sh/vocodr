import SwiftUI

/// kagan's night behind the Settings window: deep navy, film grain and a faint etched hatch, like a
/// woodcut sky. Increase Contrast leaves the plain navy.
struct NightSky: View {
    enum Depth {
        case window
        case sidebar
    }

    var depth = Depth.window
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            if contrast != .increased {
                Grain().opacity(0.5)
                Canvas { context, size in
                    var hatch = Path()
                    var x = -size.height
                    while x < size.width {
                        hatch.move(to: CGPoint(x: x, y: size.height))
                        hatch.addLine(to: CGPoint(x: x + size.height, y: 0))
                        x += 9
                    }
                    context.stroke(hatch, with: .color(Pedal.cream.opacity(0.035)), lineWidth: 0.5)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var colors: [Color] {
        switch depth {
        case .window: [Pedal.deepNavy, Color(hex: 0x0B0F1A)]
        case .sidebar: [Color(hex: 0x0C1120), Color(hex: 0x070A13)]
        }
    }
}

/// A section title in the silkscreen style: small caps, tracked, cream at 60 percent.
struct NightHeader: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 10, weight: .bold))
            .tracking(1.6)
            .foregroundStyle(Pedal.cream.opacity(0.6))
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

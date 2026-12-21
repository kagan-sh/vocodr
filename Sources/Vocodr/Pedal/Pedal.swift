import CoreGraphics
import SwiftUI

/// The pedal look: kagan night navy, cream, and ember enamel.
enum Pedal {
    static let navy = Color(hex: 0x141A2C)
    static let deepNavy = Color(hex: 0x111829)
    static let cream = Color(hex: 0xEFE9DE)
    static let dim = Color(hex: 0x8F96A3)
    static let ember = Color(hex: 0xE57D3E)
    static let deepEmber = Color(hex: 0xB34D25)
    static let inkEmber = Color(hex: 0x9E421A)
    static let emberGradient = LinearGradient(
        colors: [Color(hex: 0xF6BD6A), Color(hex: 0xE2733F)], startPoint: .top, endPoint: .bottom
    )
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }
}

/// Ember enamel: a warm radial gradient lit from the top left, fine film grain, and a gloss on top.
struct Enamel: View {
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack {
                RadialGradient(
                    stops: [
                        .init(color: Color(hex: 0xF6AD6B), location: 0),
                        .init(color: Color(hex: 0xE57D3E), location: 0.45),
                        .init(color: Color(hex: 0xB34D25), location: 1),
                    ],
                    center: UnitPoint(x: 0.3, y: 0), startRadius: 0, endRadius: 1.2 * max(size.width, size.height)
                )
                Grain()
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.28), location: 0), .init(color: .white.opacity(0), location: 0.3),
                    ],
                    startPoint: .top, endPoint: .bottom
                )
            }
        }
        .accessibilityHidden(true)
    }
}

/// White specks at low opacity, tiled from one small image made once.
struct Grain: View {
    @MainActor static let tile: Image = {
        let side = 96
        let count = side * side
        var state: UInt64 = 0x9E37_79B9_7F4A_7C15
        var pixels = Data(count: count * 4)
        pixels.withUnsafeMutableBytes { raw in
            guard let bytes = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            for index in 0..<count {
                state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let alpha = UInt8(truncatingIfNeeded: (state >> 33) % 24)
                let offset = index * 4
                bytes[offset] = alpha
                bytes[offset + 1] = alpha
                bytes[offset + 2] = alpha
                bytes[offset + 3] = alpha
            }
        }
        let image = CGDataProvider(data: pixels as CFData).flatMap {
            CGImage(
                width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: $0, decode: nil, shouldInterpolate: false, intent: .defaultIntent
            )
        }
        return image.map { Image(decorative: $0, scale: 2) } ?? Image(systemName: "circle.fill")
    }()

    var body: some View {
        Rectangle()
            .fill(ImagePaint(image: Self.tile))
            .allowsHitTesting(false)
    }
}

/// "voco" plus "dr", heavy and tight. On enamel it is silkscreened: navy with a cream "dr".
struct Wordmark: View {
    enum Surface {
        case night
        case enamel
    }

    let size: CGFloat
    var surface = Surface.night
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: "voco").foregroundStyle(voco)
            Text(verbatim: "dr").foregroundStyle(dr)
        }
        .font(.system(size: size, weight: .heavy))
        .tracking(-0.05 * size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vocodr")
    }

    private var voco: Color {
        switch surface {
        case .night: colorScheme == .dark ? Pedal.cream : Pedal.navy
        case .enamel: Pedal.navy
        }
    }

    private var dr: AnyShapeStyle {
        switch surface {
        case .night: colorScheme == .dark ? AnyShapeStyle(Pedal.emberGradient) : AnyShapeStyle(Pedal.deepEmber)
        case .enamel: AnyShapeStyle(Pedal.cream)
        }
    }
}

/// Small caps printed on the pedal: navy on ember.
struct Silkscreen: View {
    let text: String
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 9.5, weight: contrast == .increased ? .heavy : .bold))
            .tracking(0.16 * 9.5)
            .foregroundStyle(Pedal.navy)
    }
}

/// The pedal's lamp: glowing ember when on, dark when off, blinking while it loads.
struct StatusLight: View {
    enum State: Equatable {
        case on
        case off
        case blinking
    }

    let state: State
    var size: CGFloat = 10
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        Circle()
            .fill(
                lit
                    ? AnyShapeStyle(
                        RadialGradient(
                            colors: [Color(hex: 0xFFF4D6), Color(hex: 0xFFB347), Color(hex: 0xE0601F)], center: .center,
                            startRadius: 0, endRadius: size / 2))
                    : AnyShapeStyle(Color(hex: 0x2A1A14))
            )
            .overlay(Circle().strokeBorder(Pedal.navy, lineWidth: 1.2))
            .shadow(color: lit ? Color(hex: 0xFFE08A) : .clear, radius: size * 0.5)
            .shadow(color: lit ? Color(hex: 0xFF8A2A).opacity(0.8) : .clear, radius: size)
            .frame(width: size, height: size)
            .task(id: state == .blinking && !reduceMotion) {
                dimmed = false
                guard state == .blinking, !reduceMotion else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(500))
                    dimmed.toggle()
                }
            }
            .accessibilityHidden(true)
    }

    private var lit: Bool {
        switch state {
        case .on: true
        case .off: false
        case .blinking: !dimmed
        }
    }
}

import SwiftUI

/// The chicken-head knob of design/icon.svg, drawn in that file's 200-unit space around its center
/// (100, 100): a dark round base, the ridged head, and a cream pointer.
enum ChickenHead {
    /// From the center to the tip of the head, in icon units.
    static let reach = 66.0
    /// From the center to the outer end of a tick.
    static let tickReach = 83.0
    static let baseRadius = 46.0

    /// The ticks at `ticks` degrees; `unit` is points per icon unit.
    static func draw(in context: GraphicsContext, center: CGPoint, unit: CGFloat, ticks: [Double], tickOpacity: Double)
    {
        var context = context
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: unit, y: unit)
        let ink = GraphicsContext.Shading.color(Pedal.navy.opacity(tickOpacity))
        for tick in ticks {
            var tickContext = context
            tickContext.rotate(by: .degrees(tick))
            tickContext.stroke(tickLine, with: ink, style: tickStyle)
        }
    }

    /// The knob turned to `angle`.
    static func draw(in context: GraphicsContext, center: CGPoint, unit: CGFloat, angle: Double) {
        var context = context
        context.translateBy(x: center.x, y: center.y)
        context.scaleBy(x: unit, y: unit)
        context.drawLayer { layer in
            layer.addFilter(.shadow(color: shadow, radius: 7, x: 0, y: 9))
            layer.fill(base, with: baseShading)
            layer.stroke(rim, with: .color(rimColor), lineWidth: 1.5)
            layer.rotate(by: .degrees(angle))
            layer.fill(head, with: headShading)
            layer.fill(shine, with: .color(shineColor))
            layer.fill(pointer, with: .color(Pedal.cream))
        }
    }

    private static let tickStyle = StrokeStyle(lineWidth: 5, lineCap: .round)
    private static let tickLine = Path { path in
        path.move(to: CGPoint(x: 0, y: -83))
        path.addLine(to: CGPoint(x: 0, y: -69))
    }
    private static let base = Path(ellipseIn: CGRect(x: -46, y: -46, width: 92, height: 92))
    private static let rim = Path(ellipseIn: CGRect(x: -45, y: -45, width: 90, height: 90))
    private static let pointer = Path(roundedRect: CGRect(x: -3, y: -56, width: 6, height: 30), cornerRadius: 3)
    private static let shadow = Color(hex: 0x3A1206).opacity(0.75)
    private static let rimColor = Color.white.opacity(0.13)
    private static let shineColor = Color.white.opacity(0.094)
    private static let baseShading = GraphicsContext.Shading.radialGradient(
        Gradient(colors: [Color(hex: 0x3C404C), Color(hex: 0x0F1116)]),
        center: CGPoint(x: -11, y: -18), startRadius: 0, endRadius: 69)
    private static let headShading = GraphicsContext.Shading.linearGradient(
        Gradient(stops: [
            .init(color: Color(hex: 0x0B0C10), location: 0),
            .init(color: Color(hex: 0x2C2F38), location: 0.3),
            .init(color: Color(hex: 0x555A67), location: 0.5),
            .init(color: Color(hex: 0x22252C), location: 0.7),
            .init(color: Color(hex: 0x0B0C10), location: 1),
        ]),
        startPoint: CGPoint(x: -18, y: 0), endPoint: CGPoint(x: 18, y: 0))
    private static let head = Path { path in
        path.move(to: CGPoint(x: -14, y: -54))
        path.addQuadCurve(to: CGPoint(x: 14, y: -54), control: CGPoint(x: 0, y: -66))
        path.addLine(to: CGPoint(x: 18, y: 50))
        path.addQuadCurve(to: CGPoint(x: -18, y: 50), control: CGPoint(x: 0, y: 60))
        path.closeSubpath()
    }

    private static let shine = Path { path in
        path.move(to: CGPoint(x: -14, y: -54))
        path.addQuadCurve(to: CGPoint(x: 14, y: -54), control: CGPoint(x: 0, y: -66))
        path.addLine(to: CGPoint(x: 15, y: -40))
        path.addQuadCurve(to: CGPoint(x: -15, y: -40), control: CGPoint(x: 0, y: -48))
        path.closeSubpath()
    }
}

/// The knob alone. It animates its turn, so a knob that moves to a new detent sweeps there.
struct ChickenHeadView: View, Animatable {
    var angle: Double

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            ChickenHead.draw(
                in: context, center: CGPoint(x: size.width / 2, y: size.height / 2),
                unit: side / (2 * ChickenHead.reach), angle: angle
            )
        }
        .accessibilityHidden(true)
    }
}

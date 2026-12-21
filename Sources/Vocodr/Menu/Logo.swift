import AppKit
import SwiftUI
import VocodrCore

/// Images for the menu bar and the menu. The menu bar knob is design/menubar.svg drawn in code: AppKit's
/// SVG renderer drops that file's mask, so the pointer would not be cut out. Every frame is drawn once,
/// at launch, so the menu bar only swaps images.
@MainActor
enum Logo {
    static let menuBar = knob(pointingAt: 45)
    static let menuBarSweep = KnobSweep.angles.map { knob(pointingAt: $0, lit: $0) }
    private static var headerCache: [StatusLine: NSImage] = [:]

    /// The menu's header row, the wordmark and the status, in the menu's light or dark appearance.
    static func header(_ status: StatusLine) -> NSImage {
        if let cached = headerCache[status] { return cached }
        let light = render(MenuHeader(status: status), scheme: .light)
        let dark = render(MenuHeader(status: status), scheme: .dark)
        let size = light?.size ?? NSSize(width: 120, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let isDark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            (isDark ? dark : light)?.draw(in: rect)
            return true
        }
        if headerCache.count >= 16 { headerCache.removeAll(keepingCapacity: true) }
        headerCache[status] = image
        return image
    }

    private static func render<Content: View>(_ view: Content, scheme: ColorScheme) -> NSImage? {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, scheme))
        renderer.scale = 2
        return renderer.nsImage
    }

    // menubar.svg, 24 units square, shown at 18 points: seven ticks round a disc with the pointer cut
    // out. With `lit` set, that tick is full and the others are faint.
    private static func knob(pointingAt angle: Double, lit: Double? = nil) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let unit = NSAffineTransform()
            // An eighth of a point up puts the side ticks on whole pixels at 2x.
            unit.translateX(by: 0, yBy: -0.125)
            unit.scale(by: 18 / 24)
            unit.concat()
            for tick in KnobSweep.angles {
                NSColor.black.withAlphaComponent(lit == nil || lit == tick ? 1 : 0.35).set()
                let line = NSBezierPath()
                line.move(to: NSPoint(x: 12, y: 1.6))
                line.line(to: NSPoint(x: 12, y: 3.2))
                line.lineWidth = 2
                line.lineCapStyle = .round
                line.transform(using: turn(by: tick))
                line.stroke()
            }
            NSColor.black.set()
            NSBezierPath(ovalIn: NSRect(x: 12 - 7.3, y: 12.5 - 7.3, width: 14.6, height: 14.6)).fill()
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            let pointer = NSBezierPath(
                roundedRect: NSRect(x: 11, y: 5.2, width: 2, height: 6.6), xRadius: 1, yRadius: 1)
            pointer.transform(using: turn(by: angle))
            pointer.fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func turn(by angle: Double) -> AffineTransform {
        var turn = AffineTransform(translationByX: 12, byY: 12.5)
        turn.rotate(byDegrees: angle)
        turn.translate(x: -12, y: -12.5)
        return turn
    }
}

private struct MenuHeader: View {
    let status: StatusLine

    var body: some View {
        HStack(spacing: 6) {
            Wordmark(size: 14)
                .padding(.trailing, 6)
            if let dot = status.dot {
                Circle()
                    .fill(dot == .ready ? Color.green : Pedal.ember)
                    .frame(width: 7, height: 7)
            }
            Text(status.text)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }
}

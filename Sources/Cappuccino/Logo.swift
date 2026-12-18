import AppKit

/// The cup drawn from the bundled SVGs: in color for the menu header and About, and as a
/// monochrome template for the menu bar. While Cappuccino listens or speaks the menu bar shows a
/// filled cup, still: redrawing the status item per frame costs a quarter of a core.
@MainActor
enum Logo {
    static let color = load("Logo")
    static let menuBar = template(load("MenuBarIcon"))
    static let menuBarActive = template(NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
        // The paths of MenuBarIcon.svg (32 × 32), with the cup filled and the wave cut out of it.
        let scale = NSAffineTransform()
        scale.scale(by: 18 / 32)
        scale.concat()
        NSColor.black.set()
        NSBezierPath(ovalIn: NSRect(x: 13.5 - 12, y: 16 - 12, width: 24, height: 24)).fill()
        let handle = NSBezierPath()
        handle.move(to: NSPoint(x: 24.3, y: 13.3))
        handle.line(to: NSPoint(x: 26.4, y: 13.3))
        handle.appendArc(withCenter: NSPoint(x: 26.4, y: 16), radius: 2.7, startAngle: 270, endAngle: 90)
        handle.line(to: NSPoint(x: 24.3, y: 18.7))
        handle.lineWidth = 2.4
        handle.lineCapStyle = .round
        handle.stroke()
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: 7, y: 16))
        for (x, y) in [(8.6, 16), (10.6, 11), (13.6, 21), (16.6, 14), (18.4, 16), (20.0, 16)] as [(CGFloat, CGFloat)] {
            wave.line(to: NSPoint(x: x, y: y))
        }
        wave.lineWidth = 2.2
        wave.lineCapStyle = .round
        wave.lineJoinStyle = .round
        NSGraphicsContext.current?.compositingOperation = .destinationOut
        wave.stroke()
        return true
    })

    private static func template(_ image: NSImage) -> NSImage {
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }

    private static func load(_ name: String) -> NSImage {
        Bundle.main.url(forResource: name, withExtension: "svg").flatMap(NSImage.init(contentsOf:)) ?? NSImage()
    }
}

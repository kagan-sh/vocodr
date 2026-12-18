import AppKit

/// The cup drawn from the bundled SVGs: in color for the menu header and About, and as a
/// monochrome template for the menu bar, where `opacity` makes the listening pulse.
@MainActor
enum Logo {
    static let color = load("Logo")
    private static let master = load("MenuBarIcon")

    static func menuBar(opacity: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            master.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func load(_ name: String) -> NSImage {
        Bundle.main.url(forResource: name, withExtension: "svg").flatMap(NSImage.init(contentsOf:)) ?? NSImage()
    }
}

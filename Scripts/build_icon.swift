// Builds AppIcon.icns from Resources/Logo.svg: the logo in color on a dark rounded tile.
//   swift Scripts/build_icon.swift Resources/Logo.svg <out>/AppIcon.icns
import AppKit

let arguments = CommandLine.arguments
guard arguments.count == 3, let logo = NSImage(contentsOf: URL(filePath: arguments[1])) else {
    FileHandle.standardError.write(Data("usage: build_icon.swift Logo.svg AppIcon.icns\n".utf8))
    exit(1)
}
let output = URL(filePath: arguments[2])
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

func render(pixels: Int) throws -> Data {
    let side = CGFloat(pixels)
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    // The macOS icon grid: an 824/1024 tile, centered, with a continuous-looking corner.
    let tile = NSRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 100 / 1024, dy: side * 100 / 1024)
    let shape = NSBezierPath(roundedRect: tile, xRadius: tile.width * 0.225, yRadius: tile.width * 0.225)
    NSGradient(
        starting: NSColor(srgbRed: 0x2A / 255, green: 0x25 / 255, blue: 0x30 / 255, alpha: 1),
        ending: NSColor(srgbRed: 0x14 / 255, green: 0x13 / 255, blue: 0x18 / 255, alpha: 1)
    )?.draw(in: shape, angle: -90)
    logo.draw(in: tile.insetBy(dx: tile.width * 0.13, dy: tile.width * 0.13))
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    return png
}

for points in [16, 32, 128, 256, 512] {
    try render(pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try render(pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(filePath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path(percentEncoded: false), "-o", output.path(percentEncoded: false)]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)

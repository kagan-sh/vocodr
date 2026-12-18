// Builds AppIcon.icns from Resources/Logo.svg (a copy of design/icon.svg), drawn by WebKit: AppKit's
// SVG renderer drops the master's grain, shadow and enamel. The master is its own tile, placed on the
// macOS icon grid (824 of 1024 points).
//   swift scripts/build_icon.swift Resources/Logo.svg <out>/AppIcon.icns
import AppKit
import WebKit

@MainActor
final class Loaded: NSObject, WKNavigationDelegate {
    private var done: CheckedContinuation<Void, Never>?

    func wait(for web: WKWebView, html: String) async {
        web.navigationDelegate = self
        await withCheckedContinuation {
            done = $0
            web.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        done?.resume()
        done = nil
    }
}

@MainActor
func rasterize(_ svg: URL, points: Int) async throws -> CGImage {
    let source = try Data(contentsOf: svg).base64EncodedString()
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: points, height: points))
    web.setValue(false, forKey: "drawsBackground")
    await Loaded().wait(
        for: web,
        html: """
            <html><body style="margin:0;background:transparent">
            <img style="display:block;width:\(points)px;height:\(points)px" src="data:image/svg+xml;base64,\(source)">
            </body></html>
            """)
    let snapshot = WKSnapshotConfiguration()
    snapshot.snapshotWidth = NSNumber(value: points)
    var rect = NSRect(x: 0, y: 0, width: points, height: points)
    guard
        let image = try await web.takeSnapshot(configuration: snapshot).cgImage(
            forProposedRect: &rect, context: nil, hints: nil)
    else { throw CocoaError(.fileReadCorruptFile) }
    return image
}

func render(_ master: CGImage, pixels: Int) throws -> Data {
    let side = CGFloat(pixels)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else { throw CocoaError(.fileWriteUnknown) }
    context.interpolationQuality = .high
    context.draw(
        master, in: CGRect(x: 0, y: 0, width: side, height: side).insetBy(dx: side * 100 / 1024, dy: side * 100 / 1024))
    guard let image = context.makeImage(),
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    return png
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else {
    FileHandle.standardError.write(Data("usage: build_icon.swift Logo.svg AppIcon.icns\n".utf8))
    exit(1)
}
let output = URL(filePath: arguments[2])
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

let master = try await rasterize(URL(filePath: arguments[1]), points: 1024)
for points in [16, 32, 128, 256, 512] {
    try render(master, pixels: points).write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try render(master, pixels: points * 2).write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(filePath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path(percentEncoded: false), "-o", output.path(percentEncoded: false)]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)

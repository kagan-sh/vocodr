// Builds AppIcon.icns from Resources/Logo.svg or renders any SVG to a PNG at exact pixel dimensions,
// drawn by WebKit (AppKit's SVG renderer drops grain, shadow and enamel).
//   swift scripts/build_icon.swift Resources/Logo.svg <out>/AppIcon.icns
//   swift scripts/build_icon.swift --png <in.svg> <width> <height> <out.png>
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
func rasterize(_ svg: URL, width: Int, height: Int) async throws -> CGImage {
    let source = try Data(contentsOf: svg).base64EncodedString()
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: width, height: height))
    web.setValue(false, forKey: "drawsBackground")
    await Loaded().wait(
        for: web,
        html: """
            <html><body style="margin:0;background:transparent">
            <img style="display:block;width:\(width)px;height:\(height)px" src="data:image/svg+xml;base64,\(source)">
            </body></html>
            """)
    let snapshot = WKSnapshotConfiguration()
    snapshot.snapshotWidth = NSNumber(value: width)
    var rect = NSRect(x: 0, y: 0, width: width, height: height)
    guard
        let image = try await web.takeSnapshot(configuration: snapshot).cgImage(
            forProposedRect: &rect, context: nil, hints: nil)
    else { throw CocoaError(.fileReadCorruptFile) }
    return image
}

func render(_ master: CGImage, width: Int, height: Int, insetFraction: CGFloat = 0) throws -> Data {
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    else { throw CocoaError(.fileWriteUnknown) }
    context.interpolationQuality = .high
    context.draw(master, in: bounds.insetBy(dx: bounds.width * insetFraction, dy: bounds.height * insetFraction))
    guard let image = context.makeImage(),
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileWriteUnknown) }
    return png
}

let arguments = CommandLine.arguments
if arguments.count == 6, arguments[1] == "--png", let width = Int(arguments[3]), let height = Int(arguments[4]),
    width > 0, height > 0
{
    let master = try await rasterize(URL(filePath: arguments[2]), width: width, height: height)
    try render(master, width: width, height: height).write(to: URL(filePath: arguments[5]))
    exit(0)
}
guard arguments.count == 3 else {
    FileHandle.standardError.write(
        Data("usage: build_icon.swift Logo.svg AppIcon.icns | --png in.svg width height out.png\n".utf8))
    exit(1)
}
let output = URL(filePath: arguments[2])
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: iconset) }

let master = try await rasterize(URL(filePath: arguments[1]), width: 1024, height: 1024)
for points in [16, 32, 128, 256, 512] {
    try render(master, width: points, height: points, insetFraction: 100.0 / 1024.0)
        .write(to: iconset.appending(path: "icon_\(points)x\(points).png"))
    try render(master, width: points * 2, height: points * 2, insetFraction: 100.0 / 1024.0)
        .write(to: iconset.appending(path: "icon_\(points)x\(points)@2x.png"))
}
let iconutil = Process()
iconutil.executableURL = URL(filePath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path(percentEncoded: false), "-o", output.path(percentEncoded: false)]
try iconutil.run()
iconutil.waitUntilExit()
exit(iconutil.terminationStatus)

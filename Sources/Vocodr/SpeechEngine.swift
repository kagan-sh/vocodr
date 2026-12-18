import Foundation
import VocodrCore

/// Makes the audio for one voice, line by line. It reports what it makes as `HelperEvent`s, so the
/// speech queue works the same for every engine.
@MainActor
protocol SpeechEngine: AnyObject {
    var sampleRate: Double { get }
    func start(onEvent: @escaping @MainActor (HelperEvent) -> Void, onExit: @escaping @MainActor (String) -> Void)
    func make(line: Int, text: String, steps: Int, tone: Tone)
    func cancel(through line: Int)
    func shutDown()
}

/// Where the voice helper and uv write their output.
enum HelperLog {
    static let url = AppPaths.support.appending(path: "helper.log")

    static var path: String {
        url.path(percentEncoded: false)
    }

    static func open() -> FileHandle? {
        if !FileManager.default.fileExists(atPath: path) {
            FileManager.default.createFile(atPath: path, contents: nil)
        }
        let handle = FileHandle(forWritingAtPath: path)
        _ = try? handle?.seekToEnd()
        return handle
    }
}

import Foundation
import VocodrCore

enum SetupCLI {
    enum InstallResult {
        case linked(String)
        case failed(String)
    }

    static func install() -> InstallResult {
        let source = Bundle.main.bundleURL.appending(path: "Contents/Helpers/vocodr")
        let files = FileManager.default
        guard files.isExecutableFile(atPath: source.path(percentEncoded: false)) else {
            return .failed("Bundled vocodr binary not found in the app bundle.")
        }
        let home = files.homeDirectoryForCurrentUser
        let candidates = [
            URL(filePath: "/opt/homebrew/bin/vocodr"),
            URL(filePath: "/usr/local/bin/vocodr"),
            home.appending(path: ".local/bin/vocodr"),
        ]
        for destination in candidates {
            let folder = destination.deletingLastPathComponent()
            if destination.path.hasPrefix(home.path) {
                try? files.createDirectory(at: folder, withIntermediateDirectories: true)
            }
            guard files.isWritableFile(atPath: folder.path(percentEncoded: false)) else { continue }
            try? files.removeItem(at: destination)
            do {
                try files.createSymbolicLink(at: destination, withDestinationURL: source)
                return .linked(destination.path(percentEncoded: false))
            } catch {
                continue
            }
        }
        return .failed("Could not link automatically. Link Contents/Helpers/vocodr into your PATH.")
    }

    static func findOnPath() async -> String {
        let shell = ProcessInfo.processInfo.environment["SHELL"] ?? "/bin/zsh"
        let found = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                (try? await ChildProcess.run(
                    URL(filePath: shell), ["-ilc", "command -v vocodr"], output: FileHandle.nullDevice)) == 0
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(3))
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
        if found { return "vocodr" }
        return Bundle.main.bundleURL.appending(path: "Contents/Helpers/vocodr").path(percentEncoded: false)
    }
}

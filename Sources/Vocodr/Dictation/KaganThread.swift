import AppKit
import VocodrCore

struct KaganThread: Sendable {
    private let cli: URL
    private let id: String

    static func find(in app: NSRunningApplication, windowTitle: String?) async -> KaganThread? {
        guard app.bundleIdentifier == "kagan.kg", let windowTitle, let bundle = app.bundleURL else { return nil }
        let cli = bundle.appending(path: "Contents/MacOS/kg")
        let reply = FileManager.default.temporaryDirectory.appending(path: "vocodr-kagan-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: reply) }
        do {
            try Data().write(to: reply)
            guard try await ChildProcess.run(cli, ["sidebar", "--json"], output: FileHandle(forWritingTo: reply)) == 0
            else { return nil }
            return try KaganSidebar(reply: Data(contentsOf: reply)).threadID(shownIn: windowTitle)
                .map { KaganThread(cli: cli, id: $0) }
        } catch {
            return nil
        }
    }

    func send(_ text: String) async throws {
        guard try await ChildProcess.run(cli, ["thread", "send", id, "--", text]) == 0 else {
            throw PasteRefusal.lockUnreachable
        }
    }
}

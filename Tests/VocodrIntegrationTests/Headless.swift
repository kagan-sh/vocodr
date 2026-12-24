import AppKit
import CoreGraphics
import Darwin
import Foundation
import Testing
import VocodrCore

enum HeadlessError: Error, CustomStringConvertible {
    case failed(String)

    var description: String {
        switch self {
        case .failed(let message): message
        }
    }
}

@MainActor
final class Headless {
    let folder: ScratchFolder
    let data: URL
    let controlPath: String
    let suite: String
    let process: Process
    let logURL: URL
    let initialModels: [String]

    private init(
        folder: ScratchFolder, data: URL, controlPath: String, suite: String, process: Process, logURL: URL,
        initialModels: [String]
    ) {
        self.folder = folder
        self.data = data
        self.controlPath = controlPath
        self.suite = suite
        self.process = process
        self.logURL = logURL
        self.initialModels = initialModels
    }

    static func start(seeded: [String: Any] = [:]) async throws -> Headless {
        let folder = try ScratchFolder()
        let data = folder.url.appending(path: "data", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: data, withIntermediateDirectories: true)
        let controlPath = data.appending(path: "control.sock").path(percentEncoded: false)
        let suite = "vocodr.headless.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        for (key, value) in seeded { defaults.set(value, forKey: key) }
        defaults.synchronize()
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let catalog = repo.appending(path: "Resources/catalog.json")
        let binary = Products.directory.appending(path: "Vocodr")
        guard FileManager.default.isExecutableFile(atPath: binary.path(percentEncoded: false)) else {
            throw HeadlessError.failed("debug Vocodr binary is missing at \(binary.path(percentEncoded: false))")
        }
        let logURL = data.appending(path: "app.log")
        FileManager.default.createFile(atPath: logURL.path(percentEncoded: false), contents: nil)
        let log = try FileHandle(forWritingTo: logURL)
        let process = Process()
        process.executableURL = binary
        process.arguments = []
        var environment = ProcessInfo.processInfo.environment
        environment["VOCODR_DATA_DIR"] = data.path(percentEncoded: false)
        environment["VOCODR_HEADLESS"] = controlPath
        environment["VOCODR_HEADLESS_SUITE"] = suite
        environment["VOCODR_CATALOG"] = catalog.path(percentEncoded: false)
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = log
        process.standardError = log
        try process.run()
        try? log.close()
        let models = tree(data.appending(path: "models"))
        let app = Headless(
            folder: folder, data: data, controlPath: controlPath, suite: suite, process: process, logURL: logURL,
            initialModels: models)
        do {
            try await app.waitForReady()
            try app.checkQuiet()
        } catch {
            try? await app.close()
            throw error
        }
        return app
    }

    func close() async throws {
        if process.isRunning {
            _ = try? send(["command": "quit"])
            let deadline = ContinuousClock.now + .seconds(3)
            while process.isRunning, ContinuousClock.now < deadline {
                try? await Task.sleep(for: .milliseconds(20))
            }
            if process.isRunning {
                process.terminate()
                try? await Task.sleep(for: .milliseconds(200))
            }
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
    }

    func checkQuiet() throws {
        let pid = process.processIdentifier
        if Self.windows(ownedBy: pid) != 0 {
            throw HeadlessError.failed("the headless app put a window on screen")
        }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == pid {
            throw HeadlessError.failed("the headless app became the front app")
        }
        let general = NSPasteboard.general
        let currentText = general.string(forType: .string)
        let currentFile = general.string(forType: .fileURL)
        for event in (try? events()) ?? [] where event["type"] as? String == "paste" {
            if let text = event["text"] as? String, !text.isEmpty, text == currentText {
                throw HeadlessError.failed("the general clipboard holds pasted text")
            }
            for file in event["files"] as? [String] ?? [] {
                let url = URL(fileURLWithPath: file).absoluteString
                if url == currentText || url == currentFile {
                    throw HeadlessError.failed("the general clipboard holds a pasted file")
                }
            }
        }
    }

    func verifyNoDownloads() throws {
        let now = Self.tree(data.appending(path: "models"))
        if now != initialModels {
            throw HeadlessError.failed("the run wrote model files: \(now)")
        }
    }

    private static func tree(_ url: URL) -> [String] {
        guard let enumerator = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil) else {
            return []
        }
        return enumerator.compactMap { ($0 as? URL)?.path(percentEncoded: false) }.sorted()
    }

    private static func windows(ownedBy pid: Int32) -> Int {
        let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[CFString: Any]] ?? []
        return list.filter { ($0[kCGWindowOwnerPID] as? pid_t) == pid }.count
    }

    private func waitForReady() async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while ContinuousClock.now < deadline {
            guard process.isRunning else {
                throw HeadlessError.failed("the headless app quit at launch:\n\(diagnostics())")
            }
            if let state = try? state(), let voice = state["voice"] as? [String: Any],
                let phase = voice["phase"] as? String, phase == "ready",
                let dictation = state["dictation"] as? [String: Any], dictation["loaded"] as? Bool == true
            {
                return
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        throw HeadlessError.failed("the headless app was not ready in 60 s:\n\(diagnostics())")
    }

    func diagnostics() -> String {
        let log = (try? String(contentsOf: logURL, encoding: .utf8)) ?? ""
        return log.isEmpty ? "(no app log)" : log
    }

    func send(_ object: [String: Any]) throws -> [String: Any] {
        let fd: Int32
        do {
            fd = try UnixSocket.connect(to: controlPath)
        } catch {
            throw HeadlessError.failed("control connect: \(error)\n\(diagnostics())")
        }
        defer { Darwin.close(fd) }
        UnixSocket.setTimeout(fd, seconds: 15)
        var bytesOut = [UInt8](try JSONSerialization.data(withJSONObject: object))
        bytesOut.append(10)
        let line: Data
        do {
            try UnixSocket.write(Data(bytesOut), to: fd)
            line = try UnixSocket.readLine(from: fd)
        } catch {
            throw HeadlessError.failed("control: \(error)\n\(diagnostics())")
        }
        guard !line.isEmpty else {
            throw HeadlessError.failed("control socket closed with no reply")
        }
        guard let parsed = try JSONSerialization.jsonObject(with: line) as? [String: Any] else {
            throw HeadlessError.failed("bad control reply: \(String(decoding: line, as: UTF8.self))")
        }
        return parsed
    }

    func state() throws -> [String: Any] {
        let reply = try send(["command": "state"])
        guard reply["ok"] as? Bool == true else {
            throw HeadlessError.failed("state failed: \(reply)")
        }
        return reply
    }

    func events() throws -> [[String: Any]] {
        let reply = try send(["command": "events"])
        return reply["events"] as? [[String: Any]] ?? []
    }

    func key(_ name: String, _ phase: String = "tap") throws -> [String: Any] {
        try send(["command": "key", "key": name, "phase": phase])
    }

    @discardableResult
    func setting(_ name: String, _ value: Any) throws -> [String: Any] {
        let reply = try send(["command": "setting", "name": name, "value": value])
        guard reply["ok"] as? Bool == true else {
            throw HeadlessError.failed("setting \(name) failed: \(reply)")
        }
        return reply
    }

    func png(kind: String, page: String? = nil) throws -> Data {
        let path = folder.url.appending(path: "\(kind)-\(page ?? "one").png")
        var request: [String: Any] = ["command": "png", "kind": kind, "path": path.path(percentEncoded: false)]
        if let page { request["page"] = page }
        let reply = try send(request)
        guard reply["ok"] as? Bool == true else {
            throw HeadlessError.failed("png \(kind) failed: \(reply)")
        }
        return try Data(contentsOf: path)
    }

    func audio(_ url: URL) throws {
        let reply = try send(["command": "audio", "path": url.path(percentEncoded: false)])
        guard reply["ok"] as? Bool == true else { throw HeadlessError.failed("audio failed: \(reply)") }
    }

    func hearing(text: String, words: [(text: String, start: Int, end: Int)] = []) throws {
        let raw = words.map { ["text": $0.text, "start": $0.start, "end": $0.end] as [String: Any] }
        let reply = try send(["command": "hearing", "text": text, "words": raw])
        guard reply["ok"] as? Bool == true else { throw HeadlessError.failed("hearing failed: \(reply)") }
    }

    @discardableResult
    func mark(click: Bool = false) throws -> Int {
        let reply = try send(["command": "mark", "click": click])
        guard reply["ok"] as? Bool == true, let sample = reply["sample"] as? Int else {
            throw HeadlessError.failed("mark failed: \(reply)")
        }
        return sample
    }

    @discardableResult
    func desktop(_ action: String, _ fields: [String: Any] = [:]) throws -> [String: Any] {
        var request = fields
        request["command"] = "desktop"
        request["action"] = action
        let reply = try send(request)
        guard reply["ok"] as? Bool == true else {
            throw HeadlessError.failed("desktop \(action) failed: \(reply)")
        }
        return reply
    }

    func pasteKept() throws {
        let reply = try send(["command": "pasteKept"])
        guard reply["ok"] as? Bool == true else { throw HeadlessError.failed("pasteKept failed: \(reply)") }
    }

    func toneWAV(seconds: Double = 1.2) throws -> URL {
        let sampleRate = 16_000
        let count = Int(Double(sampleRate) * seconds)
        var data = Data()
        func word(_ text: String) { data.append(Data(text.utf8)) }
        func number<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        word("RIFF")
        number(UInt32(36 + count * 2))
        word("WAVEfmt ")
        number(UInt32(16))
        number(UInt16(1))
        number(UInt16(1))
        number(UInt32(sampleRate))
        number(UInt32(sampleRate * 2))
        number(UInt16(2))
        number(UInt16(16))
        word("data")
        number(UInt32(count * 2))
        for index in 0..<count {
            let value = sin(2 * Double.pi * 440 * Double(index) / Double(sampleRate)) * 12_000
            number(Int16(value))
        }
        let url = folder.url.appending(path: "tone-\(UUID().uuidString.prefix(6)).wav")
        try data.write(to: url)
        return url
    }

    func cli(_ arguments: [String]) async throws -> Products.Run {
        try await Products.run(
            Products.cli, arguments, environment: ["VOCODR_DATA_DIR": data.path(percentEncoded: false)])
    }

    func waitUntil(_ description: String, timeout: Duration = .seconds(30), _ condition: () throws -> Bool) async throws
    {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if try condition() { return }
            try? await Task.sleep(for: .milliseconds(15))
        }
        let current = (try? state()).map { "\($0)" } ?? "(state unavailable)"
        let seen = (try? events()).map { "\($0)" } ?? "(events unavailable)"
        throw HeadlessError.failed(
            "timed out waiting for \(description); state: \(current); events: \(seen)\n\(diagnostics())")
    }
}

@MainActor
func withHeadless(seeded: [String: Any] = [:], _ body: (Headless) async throws -> Void) async throws {
    let app = try await Headless.start(seeded: seeded)
    do {
        try await body(app)
        try app.checkQuiet()
        try await app.close()
    } catch {
        try? await app.close()
        throw error
    }
    try app.verifyNoDownloads()
}

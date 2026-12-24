import Foundation
import Testing
import VocodrCore

@MainActor
struct HeadlessScenarios {
    private static func voice(_ state: [String: Any]) -> [String: Any] {
        state["voice"] as? [String: Any] ?? [:]
    }

    private func notes(_ app: Headless) throws -> (pid: Int, window: Int, tab: Int, field: Int) {
        let pid = try app.desktop("addApp", ["name": "Notes", "id": "com.apple.Notes"])["pid"] as? Int ?? 0
        let window =
            try app.desktop("addWindow", ["app": pid, "title": "Note"])["id"] as? Int ?? 0
        let tab =
            try app.desktop("addTab", ["app": pid, "window": window, "title": "Inbox", "selected": true])["id"]
            as? Int ?? 0
        let field =
            try app.desktop("addField", ["app": pid, "window": window, "title": "Body"])["id"] as? Int ?? 0
        try app.desktop("front", ["app": pid])
        try app.desktop("focus", ["id": field])
        return (pid, window, tab, field)
    }

    private func pasteEvents(_ app: Headless) throws -> [[String: Any]] {
        try app.events().filter { $0["type"] as? String == "paste" }
    }

    private func returnEvents(_ app: Headless) throws -> [[String: Any]] {
        try app.events().filter { $0["type"] as? String == "return" }
    }

    private func samples(_ app: Headless) throws -> Int {
        (try app.state()["microphone"] as? [String: Any] ?? [:])["samples"] as? Int ?? 0
    }

    private func started(_ app: Headless, timeout: Duration = .seconds(12), _ condition: @escaping () throws -> Bool)
        async throws
    {
        try await app.waitUntil("condition", timeout: timeout, condition)
    }

    private func endCall(_ app: Headless) async throws {
        #expect(try app.key("call")["delivered"] as? Bool == true)
        try await started(app) {
            (try app.state()["call"] as? [String: Any] ?? [:])["active"] as? Bool == false
        }
    }

    private func startLockedCall(_ app: Headless, lock: String) async throws {
        #expect(try app.key("call")["delivered"] as? Bool == true)
        try await started(app) {
            let call = try app.state()["call"] as? [String: Any] ?? [:]
            return call["active"] as? Bool == true && call["lock"] as? String == lock
        }
    }

    private func captureThenFocus(_ app: Headless, field: Int) async throws {
        try await started(app, timeout: .seconds(8)) {
            (try app.state()["call"] as? [String: Any] ?? [:])["phase"] as? String == "capturing"
        }
        try app.desktop("focus", ["id": field])
        try await started(app, timeout: .seconds(12)) {
            try self.pasteEvents(app).count == 1 && self.returnEvents(app).count == 1
        }
    }

    private func fakeKagan(_ app: Headless) throws -> (bundle: String, log: String) {
        let bundle = app.folder.url.appending(path: "Kagan.app", directoryHint: .isDirectory)
        let macos = bundle.appending(path: "Contents/MacOS", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: macos, withIntermediateDirectories: true)
        let log = app.folder.url.appending(path: "kg.log")
        let script = macos.appending(path: "kg")
        let reply =
            #"{"sidebar":{"sections":[],"projects":[{"id":"p1","name":"garden","kind":"standard"}],"threads":[{"id":"t1","projectId":"p1","title":"plan"}]}}"#
        let text = """
            #!/bin/sh
            { printf 'argv:'; for arg in "$@"; do printf ' [%s]' "$arg"; done; printf '\n'; printf 'stdin: '; cat; printf '\n'; } >> "\(log.path(percentEncoded: false))"
            if [ "$1" = "sidebar" ]; then printf '%s' '\(reply)'; fi
            exit 0
            """
        try Data(text.utf8).write(to: script)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: script.path(percentEncoded: false))
        return (bundle.path(percentEncoded: false), log.path(percentEncoded: false))
    }

    private func tab(_ app: Headless, id: Int) throws -> Int {
        let events = try app.events().filter { $0["type"] as? String == "tab" }
        return events.last?["id"] as? Int ?? -1
    }

    @Test func twoNamedAgentsAndEscapeSkipsOne() async throws {
        try await withHeadless { app in
            let first = try await app.cli(["say", "--from", "Scout", "--color", "#34B37E", "First line."])
            #expect(first.status == 0)
            try await app.waitUntil("Scout speaking") {
                let state = try app.state()
                let square = state["square"] as? [String: Any] ?? [:]
                return Self.voice(state)["isSpeaking"] as? Bool == true
                    && Self.voice(state)["from"] as? String == "Scout"
                    && state["pill"] as? String == "speaking:Scout:0"
                    && square["pill"] as? String == "speaking:Scout:0"
                    && square["face"] as? String == "speaking"
            }
            let second = try await app.cli(["say", "--from", "Nova", "Second line."])
            #expect(second.status == 0)
            try await app.waitUntil("Nova queued behind Scout") {
                let voice = Self.voice(try app.state())
                return voice["from"] as? String == "Scout" && voice["queued"] as? Int == 1
            }
            let scoutSquare = try app.state()["square"] as? [String: Any] ?? [:]
            #expect(scoutSquare["speaker"] as? String == "#34B37E")
            let escaped = try app.key("esc")
            #expect(escaped["delivered"] as? Bool == true)
            try await app.waitUntil("Nova speaking after Escape") {
                let voice = Self.voice(try app.state())
                return voice["from"] as? String == "Nova" && voice["queued"] as? Int == 0
            }
            try await app.waitUntil("Nova on the square sign") {
                let square = try app.state()["square"] as? [String: Any] ?? [:]
                return square["pill"] as? String == "speaking:Nova:0"
                    && square["speaker"] as? String == HexColor.forSpeaker("Nova").hex
            }
            let nova = Self.voice(try app.state())
            #expect(nova["color"] as? String == HexColor.forSpeaker("Nova").hex)
            try await app.waitUntil("Nova in the event log") {
                try app.events().contains {
                    $0["type"] as? String == "speaking" && $0["from"] as? String == "Nova"
                }
            }
            let events = try app.events()
            let spoken = events.filter { $0["type"] as? String == "speak" }
                .compactMap { $0["text"] as? String }
            #expect(spoken.first?.contains("first line") == true)
            #expect(spoken.contains { $0.contains("second line") })
            #expect(spoken.contains { $0.lowercased().contains("okay, first line") })
            let speakers = events.filter { $0["type"] as? String == "speaking" && $0["speaking"] as? Bool == true }
            #expect(
                speakers.contains {
                    $0["from"] as? String == "Scout" && $0["color"] as? String == "#34B37E"
                })
            #expect(
                speakers.contains {
                    $0["from"] as? String == "Nova" && $0["color"] as? String == HexColor.forSpeaker("Nova").hex
                })
            #expect(speakers.allSatisfy { ($0["at"] as? Double ?? -1) >= 0 })
            _ = try await app.cli(["stop"])
            try await app.waitUntil("speech stopped and Escape released") {
                let state = try app.state()
                let released = try app.key("esc")["delivered"] as? Bool == false
                return Self.voice(state)["isSpeaking"] as? Bool == false
                    && state["pill"] as? String == "idle" && released
            }
        }
    }

    @Test func squareColoursSizesAndFirstLook() async throws {
        try await withHeadless { app in
            let first = try app.state()
            #expect(first["look"] as? String == "square")
            #expect(first["squareColor"] as? String == "ember")
            #expect(first["squareSize"] as? String == "regular")
            #expect(first["square"] != nil)
            let said = try await app.cli(["say", "--from", "Scout", "Square test."])
            #expect(said.status == 0)
            try await app.waitUntil("square speaking") {
                let state = try app.state()
                let square = state["square"] as? [String: Any] ?? [:]
                return square["face"] as? String == "speaking" && square["visible"] as? Bool == true
            }
            var regularPanelWidth = 0.0
            for color in SquareColor.allCases {
                _ = try app.setting("squareColor", color.rawValue)
                try await app.waitUntil("square color \(color.rawValue)") {
                    let square = try app.state()["square"] as? [String: Any] ?? [:]
                    return square["color"] as? String == color.rawValue
                }
            }
            for size in SquareSize.allCases {
                _ = try app.setting("squareSize", size.rawValue)
                try await app.waitUntil("square size \(size.rawValue)") {
                    let square = try app.state()["square"] as? [String: Any] ?? [:]
                    return square["size"] as? String == size.rawValue
                        && square["bodyWidth"] as? Double == size.bodySize.width
                        && square["bodyHeight"] as? Double == size.bodySize.height
                }
                let square = try app.state()["square"] as? [String: Any] ?? [:]
                let width = square["width"] as? Double ?? 0
                if size == .regular { regularPanelWidth = width }
                #expect(width > 0)
            }
            _ = try app.setting("squareSize", SquareSize.large.rawValue)
            try await app.waitUntil("large panel") {
                let square = try app.state()["square"] as? [String: Any] ?? [:]
                return square["size"] as? String == SquareSize.large.rawValue
                    && (square["width"] as? Double ?? 0) > regularPanelWidth
            }
            let png = try app.png(kind: "square")
            #expect(png.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
            #expect(png.count > 1000)
            _ = try await app.cli(["stop"])
        }
    }

    @Test func anOlderInstallKeepsThePill() async throws {
        try await withHeadless(seeded: ["dismissedSetup": true]) { app in
            let state = try app.state()
            #expect(state["look"] as? String == "pill")
            #expect(state["square"] == nil)
        }
    }

    @Test func rendersPillMenuAndSettingsPagesOffscreen() async throws {
        try await withHeadless(seeded: ["dismissedSetup": true]) { app in
            let said = try await app.cli(["say", "--from", "Scout", "Pill test."])
            #expect(said.status == 0)
            try await app.waitUntil("pill speaking") {
                (try app.state()["displayedPill"] as? String ?? "").hasPrefix("speaking:Scout")
            }
            let pill = try app.png(kind: "pill")
            #expect(pill.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
            #expect(pill.count > 1000)
            let menu = try app.png(kind: "menu")
            #expect(menu.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
            #expect(menu.count > 1000)
            for page in ["general", "sound", "voice", "dictionary", "models", "about"] {
                let image = try app.png(kind: "settings", page: page)
                #expect(image.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
                #expect(image.count > 1000)
            }
            for kind in ["setup", "guide"] {
                let image = try app.png(kind: kind)
                #expect(image.prefix(8) == Data([137, 80, 78, 71, 13, 10, 26, 10]))
                #expect(image.count > 1000)
            }
            _ = try await app.cli(["stop"])
        }
    }

    @Test func callModeTextTurnPastesOnceThenPressesReturn() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            let target = try notes(app)
            let wav = try app.toneWAV(seconds: 0.5)
            try app.audio(wav)
            try app.hearing(text: "Hello there.")
            try await startLockedCall(app, lock: "Notes · Body")
            try await started(app, timeout: .seconds(12)) {
                try self.pasteEvents(app).count == 1 && self.returnEvents(app).count == 1
            }
            let pastes = try pasteEvents(app)
            let returns = try returnEvents(app)
            #expect(pastes.count == 1)
            #expect(pastes[0]["text"] as? String == PasteText.compose("Hello there.", addingVoiceLine: true))
            #expect(pastes[0]["where"] as? String == "Notes · Inbox · Body")
            #expect(returns.count == 1)
            #expect(returns[0]["where"] as? String == "Notes · Inbox · Body")
            #expect(target.pid > 0)
            try await endCall(app)
        }
    }

    @Test func callModeKeepsTheMessageWhenTheFrontAppChangesBeforeReturn() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            _ = try notes(app)
            let other = try app.desktop("addApp", ["name": "Mail", "id": "com.apple.mail"])["pid"] as? Int ?? 0
            let wav = try app.toneWAV(seconds: 0.5)
            try app.audio(wav)
            try app.hearing(text: "Hello there.")
            try await startLockedCall(app, lock: "Notes · Body")
            try await started(app, timeout: .seconds(12)) {
                try self.pasteEvents(app).count == 1
            }
            try app.desktop("front", ["app": other])
            try await started(app, timeout: .seconds(8)) {
                let kept = try app.state()["kept"] as? [[String: Any]] ?? []
                return kept.count == 1
            }
            let state = try app.state()
            let kept = state["kept"] as? [[String: Any]] ?? []
            #expect(kept.first?["label"] as? String == "Hello there.")
            #expect(try returnEvents(app).isEmpty)
            let pastes = try pasteEvents(app)
            #expect(pastes.count == 1)
            #expect(pastes[0]["text"] as? String == PasteText.compose("Hello there.", addingVoiceLine: true))
            try await endCall(app)
        }
    }

    @Test func setupAsksForScreenAccessOnlyFromItsTalkAndDrawButton() async throws {
        try await withHeadless(seeded: ["dismissedSetup": true, "talkAndDraw": false]) { app in
            _ = try app.png(kind: "setup")
            #expect(try app.state()["talkAndDraw"] as? Bool == false)
            #expect(try app.events().filter { $0["type"] as? String == "screenAccess" }.isEmpty)
            let pressed = try app.send(["command": "setupTalkAndDraw"])
            #expect(pressed["ok"] as? Bool == true)
            #expect(pressed["talkAndDraw"] as? Bool == true)
            #expect(try app.state()["talkAndDraw"] as? Bool == true)
            let requests = try app.events().filter { $0["type"] as? String == "screenAccess" }
            #expect(requests.count == 1)
        }
    }

    @Test func aTakeWithTwoPhotosPastesFilesInOrderAndNumbersInTheWords() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false, "talkAndDraw": true]) { app in
            _ = try notes(app)
            let wav = try app.toneWAV(seconds: 1.2)
            try app.audio(wav)
            #expect(try app.key("talk", "press")["delivered"] as? Bool == true)
            try await started(app) {
                (try app.state()["dictation"] as? [String: Any] ?? [:])["status"] as? String == "recording"
            }
            #expect(try app.key("draw")["delivered"] as? Bool == true)
            try await started(app) {
                (try app.state()["annotation"] as? [String: Any] ?? [:])["drawing"] as? Bool == true
            }
            try await started(app) {
                try self.samples(app) >= 1000
            }
            _ = try app.mark(click: true)
            let first = try app.mark()
            try await started(app) {
                try self.samples(app) >= first + 1000
            }
            let second = try app.mark()
            #expect(second > first)
            try app.hearing(
                text: "Alpha Beta Gamma Delta",
                words: [
                    ("Alpha", 0, max(0, first - 100)), ("Beta", max(0, first - 100), first + 500),
                    ("Gamma", first + 500, second + 500), ("Delta", second + 500, second + 900),
                ])
            try await started(app) {
                let events = try app.events().filter { $0["type"] as? String == "photo" }
                return events.count == 2
            }
            try await started(app) {
                try self.samples(app) >= 6000
            }
            #expect(try app.key("talk", "release")["delivered"] as? Bool == true)
            try await started(app, timeout: .seconds(10)) {
                try self.pasteEvents(app).count == 3
            }
            let pastes = try pasteEvents(app)
            let files = pastes.flatMap { $0["files"] as? [String] ?? [] }
            #expect(files.count == 2)
            #expect(files[0] != files[1])
            #expect(files.allSatisfy { FileManager.default.fileExists(atPath: $0) })
            #expect(pastes.last?["text"] as? String == "Alpha [1] Beta [2] Gamma Delta")
            let photos = try app.events().filter { $0["type"] as? String == "photo" }
            #expect(photos.count == 2)
            #expect(photos.compactMap { $0["number"] as? Int } == [1, 2])
            let kept = try app.state()["kept"] as? [[String: Any]] ?? []
            #expect(kept.first?["photos"] as? Int == 2)
        }
    }

    @Test func dictationHoldsSpeaksAndCancels() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            _ = try notes(app)
            let wav = try app.toneWAV(seconds: 1.0)
            try app.audio(wav)
            try app.hearing(text: "Hello world.")
            #expect(try app.key("talk", "press")["delivered"] as? Bool == true)
            try await started(app) {
                (try app.state()["dictation"] as? [String: Any] ?? [:])["status"] as? String == "recording"
            }
            try await started(app) {
                try self.samples(app) >= 6000
            }
            #expect(try app.key("talk", "release")["delivered"] as? Bool == true)
            try await started(app, timeout: .seconds(8)) {
                try self.pasteEvents(app).count == 1
            }
            let pastes = try pasteEvents(app)
            #expect(pastes[0]["text"] as? String == "Hello world.")
            #expect(pastes[0]["where"] as? String == "Notes · Inbox · Body")
            #expect(try app.key("talk", "press")["delivered"] as? Bool == true)
            try await started(app) {
                (try app.state()["dictation"] as? [String: Any] ?? [:])["status"] as? String == "recording"
            }
            #expect(try app.key("esc")["delivered"] as? Bool == true)
            try await started(app) {
                (try app.state()["dictation"] as? [String: Any] ?? [:])["status"] as? String == "ready"
            }
            try? await Task.sleep(for: .milliseconds(200))
            #expect(try self.pasteEvents(app).count == 1)
        }
    }

    @Test func aFailedPasteKeepsTheTakeForPasteLastDictation() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            _ = try notes(app)
            let wav = try app.toneWAV(seconds: 0.6)
            try app.audio(wav)
            try app.hearing(text: "Hello there.")
            #expect(try app.key("talk", "press")["delivered"] as? Bool == true)
            try await started(app) {
                (try app.state()["dictation"] as? [String: Any] ?? [:])["status"] as? String == "recording"
            }
            try await started(app) {
                try self.samples(app) >= 6000
            }
            try app.desktop("secureInput", ["value": true])
            #expect(try app.key("talk", "release")["delivered"] as? Bool == true)
            try await started(app) {
                let state = try app.state()
                let kept = state["kept"] as? [[String: Any]] ?? []
                let dictation = state["dictation"] as? [String: Any] ?? [:]
                return kept.count == 1 && dictation["canPasteKept"] as? Bool == true
            }
            #expect(try self.pasteEvents(app).isEmpty)
            try app.desktop("secureInput", ["value": false])
            try app.pasteKept()
            try await started(app, timeout: .seconds(8)) {
                try self.pasteEvents(app).count == 1
            }
            #expect(try self.pasteEvents(app).first?["text"] as? String == "Hello there.")
            #expect(try self.pasteEvents(app).first?["where"] as? String == "Notes · Inbox · Body")
        }
    }

    @Test func callModeLocksAcrossTabsAndHandsThePersonsTabBack() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            let pid = try app.desktop("addApp", ["name": "Notes", "id": "com.apple.Notes"])["pid"] as? Int ?? 0
            let window = try app.desktop("addWindow", ["app": pid, "title": "Inbox"])["id"] as? Int ?? 0
            let inbox =
                try app.desktop(
                    "addTab", ["app": pid, "window": window, "title": "Inbox", "selected": true])["id"] as? Int ?? 0
            let draft = try app.desktop("addTab", ["app": pid, "window": window, "title": "Draft"])["id"] as? Int ?? 0
            let inboxField =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Inbox body", "tab": inbox])["id"] as? Int ?? 0
            let draftField =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Draft body", "tab": draft])["id"] as? Int ?? 0
            try app.desktop("front", ["app": pid])
            try app.desktop("focus", ["id": inboxField])
            try app.audio(try app.toneWAV(seconds: 0.5))
            try app.hearing(text: "Hello there.")
            try await startLockedCall(app, lock: "Notes · Inbox body")
            try await captureThenFocus(app, field: draftField)
            let paste = try pasteEvents(app)[0]
            #expect(paste["where"] as? String == "Notes · Inbox · Inbox body")
            #expect(try returnEvents(app)[0]["where"] as? String == "Notes · Inbox · Inbox body")
            try await started(app) {
                let tabs = try app.events().filter { $0["type"] as? String == "tab" }
                return tabs.last?["id"] as? Int == draft
            }
            #expect(inboxField > 0 && draftField > 0 && inbox > 0)
            try await endCall(app)
        }
    }

    @Test func lockDeliversToLockedFieldWhenAnotherSameRoleFieldHasFocus() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            let pid = try app.desktop("addApp", ["name": "Notes", "id": "com.apple.Notes"])["pid"] as? Int ?? 0
            let window = try app.desktop("addWindow", ["app": pid, "title": "Inbox"])["id"] as? Int ?? 0
            let tab =
                try app.desktop(
                    "addTab", ["app": pid, "window": window, "title": "Inbox", "selected": true])["id"] as? Int ?? 0
            let locked =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Locked body", "tab": tab])["id"] as? Int ?? 0
            let other =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Other body", "tab": tab])["id"] as? Int ?? 0
            try app.desktop("front", ["app": pid])
            try app.desktop("focus", ["id": locked])
            try app.audio(try app.toneWAV(seconds: 0.5))
            try app.hearing(text: "Hello there.")
            try await startLockedCall(app, lock: "Notes · Locked body")
            try await captureThenFocus(app, field: other)
            #expect(try self.pasteEvents(app)[0]["where"] as? String == "Notes · Inbox · Locked body")
            #expect(try self.returnEvents(app)[0]["where"] as? String == "Notes · Inbox · Locked body")
            try await endCall(app)
        }
    }

    @Test func lockFindsRadioTabSelectedByValueOne() async throws {
        try await withHeadless(seeded: ["addsVoiceLine": false]) { app in
            let pid = try app.desktop("addApp", ["name": "Notes", "id": "com.apple.Notes"])["pid"] as? Int ?? 0
            let window = try app.desktop("addWindow", ["app": pid, "title": "Inbox"])["id"] as? Int ?? 0
            let radio =
                try app.desktop(
                    "addTab",
                    [
                        "app": pid, "window": window, "title": "Inbox", "role": "AXRadioButton", "value": 1,
                    ])["id"] as? Int ?? 0
            let draft =
                try app.desktop(
                    "addTab", ["app": pid, "window": window, "title": "Draft", "selected": false])["id"] as? Int ?? 0
            let locked =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Radio body", "tab": radio])["id"] as? Int ?? 0
            let draftField =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Draft body", "tab": draft])["id"] as? Int ?? 0
            try app.desktop("front", ["app": pid])
            try app.desktop("focus", ["id": locked])
            try app.audio(try app.toneWAV(seconds: 0.5))
            try app.hearing(text: "Hello there.")
            try await startLockedCall(app, lock: "Notes · Radio body")
            try await captureThenFocus(app, field: draftField)
            #expect(try self.pasteEvents(app)[0]["where"] as? String == "Notes · Inbox · Radio body")
            try await started(app) { try self.tab(app, id: draft) == draft }
            try await endCall(app)
        }
    }

    @Test func lockOnAKaganThreadSendsToTheFakeKgWithNoPasteOrReturn() async throws {
        try await withHeadless { app in
            let kagan = try fakeKagan(app)
            let pid =
                try app.desktop(
                    "addApp", ["name": "Kagan", "id": "kagan.kg", "bundle": kagan.bundle])["pid"] as? Int ?? 0
            let window = try app.desktop("addWindow", ["app": pid, "title": "plan — garden"])["id"] as? Int ?? 0
            let field =
                try app.desktop(
                    "addField", ["app": pid, "window": window, "title": "Body"])["id"] as? Int ?? 0
            try app.desktop("front", ["app": pid])
            try app.desktop("focus", ["id": field])
            try app.audio(try app.toneWAV(seconds: 0.5))
            try app.hearing(text: "Hello there.")
            try await startLockedCall(app, lock: "Kagan · Body")
            try await started(app, timeout: .seconds(12)) {
                let log = (try? String(contentsOfFile: kagan.log, encoding: .utf8)) ?? ""
                return log.contains("thread] [send] [t1]")
            }
            let log = try String(contentsOfFile: kagan.log, encoding: .utf8)
            #expect(log.contains("argv: [sidebar] [--json]"))
            #expect(log.contains("argv: [thread] [send] [t1] [--] [Hello there."))
            #expect(try self.pasteEvents(app).isEmpty)
            #expect(try self.returnEvents(app).isEmpty)
            try await endCall(app)
        }
    }
}

#if DEBUG
    import ApplicationServices
    import Darwin
    import Foundation
    import VocodrCore

    final class HeadlessControl: @unchecked Sendable {
        private let fd: Int32
        private let path: String

        init(path: String) throws {
            self.path = path
            unlink(path)
            let fd = try UnixSocket.make()
            do {
                guard try UnixSocket.withAddress(path, { bind(fd, $0, $1) }) == 0 else {
                    throw UnixSocket.lastError("bind")
                }
                guard chmod(path, 0o600) == 0 else { throw UnixSocket.lastError("chmod") }
                guard listen(fd, 16) == 0 else { throw UnixSocket.lastError("listen") }
            } catch {
                Darwin.close(fd)
                unlink(path)
                throw error
            }
            self.fd = fd
            Thread.detachNewThread { [weak self] in self?.acceptLoop() }
        }

        deinit {
            Darwin.close(fd)
            unlink(path)
        }

        private func acceptLoop() {
            while true {
                let client = Darwin.accept(fd, nil, nil)
                if client < 0 {
                    if errno == EINTR { continue }
                    return
                }
                Thread.detachNewThread { [weak self] in self?.serve(client) }
            }
        }

        private func serve(_ client: Int32) {
            UnixSocket.setTimeout(client, seconds: 10)
            let line = (try? UnixSocket.readLine(from: client)) ?? Data()
            guard !line.isEmpty else {
                Darwin.close(client)
                return
            }
            Task { @MainActor in
                let reply = await Headless.shared.handle(line)
                if let data = try? JSONSerialization.data(withJSONObject: reply) {
                    try? UnixSocket.write(data + Data([10]), to: client)
                }
                Darwin.close(client)
            }
        }
    }

    extension Headless {
        func handle(_ line: Data) async -> [String: Any] {
            guard let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                let command = object["command"] as? String
            else { return ["ok": false, "error": "bad request"] }
            switch command {
            case "state":
                return state()
            case "events":
                sample()
                return ["ok": true, "events": events.all()]
            case "key":
                let result = keys.deliver(object["key"] as? String ?? "", phase: object["phase"] as? String ?? "tap")
                return ["ok": true, "delivered": result.delivered, "id": result.id ?? 0]
            case "setting":
                return setting(object)
            case "audio":
                audio.file = object["path"] as? String
                return ["ok": true]
            case "hearing":
                return configureHearing(object)
            case "mark":
                let isClick = object["click"] as? Bool ?? false
                guard let delegate, delegate.annotation.isDrawing,
                    let sample = annotationSurface.addStroke(isClick: isClick)
                else {
                    return ["ok": false, "error": "not drawing"]
                }
                return ["ok": true, "sample": sample]
            case "desktop":
                return desktopCommand(object)
            case "pasteKept":
                guard let delegate, let entry = delegate.dictation.kept.entries.first else {
                    return ["ok": false, "error": "nothing kept"]
                }
                delegate.dictation.paste(entry)
                return ["ok": true]
            case "setupTalkAndDraw":
                guard let delegate else { return ["ok": false, "error": "not started"] }
                delegate.setup.turnOnTalkAndDraw()
                return state()
            case "png":
                return render(object)
            case "quit":
                Task {
                    try? await Task.sleep(for: .milliseconds(30))
                    exit(0)
                }
                return ["ok": true]
            default:
                return ["ok": false, "error": "unknown command"]
            }
        }

        private func setting(_ object: [String: Any]) -> [String: Any] {
            guard let delegate, let name = object["name"] as? String, let value = object["value"] else {
                return ["ok": false, "error": "bad setting"]
            }
            let preferences = delegate.preferences
            switch name {
            case "look":
                guard let raw = value as? String, let look = Look(rawValue: raw) else {
                    return ["ok": false, "error": "bad look"]
                }
                preferences.look = look
            case "squareColor":
                guard let raw = value as? String, let color = SquareColor(rawValue: raw) else {
                    return ["ok": false, "error": "bad squareColor"]
                }
                preferences.squareColor = color
            case "squareSize":
                guard let raw = value as? String, let size = SquareSize(rawValue: raw) else {
                    return ["ok": false, "error": "bad squareSize"]
                }
                preferences.squareSize = size
            case "squareStaysOnScreen":
                preferences.squareStaysOnScreen = value as? Bool ?? false
            case "squareShowsWords":
                preferences.squareShowsWords = value as? Bool ?? false
            case "talkAndDraw":
                preferences.talkAndDraw = value as? Bool ?? false
            case "addsVoiceLine":
                preferences.addsVoiceLine = value as? Bool ?? false
            case "sendsAfterPasting":
                preferences.sendsAfterPasting = value as? Bool ?? false
            case "voiceModel":
                guard let raw = value as? String else { return ["ok": false, "error": "bad voiceModel"] }
                delegate.voice.use(raw)
            default:
                return ["ok": false, "error": "unknown setting"]
            }
            return state()
        }

        private func configureHearing(_ object: [String: Any]) -> [String: Any] {
            guard let text = object["text"] as? String else { return ["ok": false, "error": "bad hearing"] }
            var words: [SpokenWord] = []
            for raw in object["words"] as? [[String: Any]] ?? [] {
                guard let text = raw["text"] as? String, let start = raw["start"] as? Int,
                    let end = raw["end"] as? Int
                else { return ["ok": false, "error": "bad word"] }
                words.append(SpokenWord(text: text, start: start, end: end))
            }
            hearing.set(text: text, words: words)
            return ["ok": true]
        }

        private func desktopCommand(_ object: [String: Any]) -> [String: Any] {
            let desktop = self.desktop
            let action = object["action"] as? String ?? ""
            switch action {
            case "addApp":
                let pid = desktop.addApp(
                    name: object["name"] as? String ?? "App", bundleIdentifier: object["id"] as? String,
                    bundleURL: (object["bundle"] as? String).map { URL(filePath: $0) })
                return ["ok": true, "pid": Int(pid)]
            case "addWindow":
                guard let app = appID(object["app"]) else { return ["ok": false, "error": "bad app"] }
                let id = desktop.addWindow(
                    app: app, title: object["title"] as? String ?? "", frame: frame(object["frame"]))
                return ["ok": true, "id": id]
            case "addTab":
                guard let app = appID(object["app"]), let window = object["window"] as? Int else {
                    return ["ok": false, "error": "bad tab"]
                }
                let id = desktop.addTab(
                    app: app, window: window, title: object["title"] as? String ?? "",
                    selected: object["selected"] as? Bool, role: object["role"] as? String ?? kAXRowRole as String,
                    value: object["value"] as? Int)
                return ["ok": true, "id": id]
            case "addField":
                guard let app = appID(object["app"]), let window = object["window"] as? Int else {
                    return ["ok": false, "error": "bad field"]
                }
                let id = desktop.addField(
                    app: app, window: window, title: object["title"] as? String ?? "",
                    role: object["role"] as? String ?? kAXTextFieldRole as String, frame: frame(object["frame"]),
                    secure: object["secure"] as? Bool ?? false, tab: object["tab"] as? Int)
                return ["ok": true, "id": id]
            case "front":
                guard let app = appID(object["app"]) else { return ["ok": false, "error": "bad app"] }
                desktop.setFrontApp(app)
                return ["ok": true]
            case "frontAfterPaste":
                guard let app = appID(object["app"]) else { return ["ok": false, "error": "bad app"] }
                desktop.setFrontAppAfterPaste(app)
                return ["ok": true]
            case "selectTab":
                guard let id = object["id"] as? Int else { return ["ok": false, "error": "bad tab"] }
                desktop.selectTab(id)
                return ["ok": true]
            case "closeField":
                guard let id = object["id"] as? Int else { return ["ok": false, "error": "bad field"] }
                desktop.closeField(id)
                return ["ok": true]
            case "focus":
                guard let id = object["id"] as? Int else { return ["ok": false, "error": "bad field"] }
                return ["ok": desktop.focus(id)]
            case "refusesFocus":
                guard let id = object["id"] as? Int else { return ["ok": false, "error": "bad field"] }
                desktop.setRefusesFocus(id, object["value"] as? Bool ?? false)
                return ["ok": true]
            case "secureInput":
                desktop.setSecureInput(object["value"] as? Bool ?? false)
                return ["ok": true]
            case "accessibility":
                desktop.setAccessibilityTrusted(object["value"] as? Bool ?? true)
                return ["ok": true]
            default:
                return ["ok": false, "error": "unknown desktop action"]
            }
        }

        private func appID(_ raw: Any?) -> pid_t? {
            if let number = raw as? NSNumber { return pid_t(number.int32Value) }
            return nil
        }

        private func frame(_ raw: Any?) -> CGRect {
            let values = (raw as? [NSNumber])?.map(\.doubleValue) ?? []
            guard values.count == 4 else { return CGRect(x: 100, y: 100, width: 600, height: 400) }
            return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
        }

        private func render(_ object: [String: Any]) -> [String: Any] {
            guard let delegate, let kind = object["kind"] as? String, let path = object["path"] as? String else {
                return ["ok": false, "error": "bad png request"]
            }
            let data: Data?
            switch kind {
            case "pill":
                data = Render.pill(delegate)
            case "square":
                data = Render.square()
            case "menu":
                data = Render.menu(delegate)
            case "settings":
                data = Render.settings(delegate, page: object["page"] as? String ?? "general")
            case "setup":
                data = Render.setup(delegate)
            case "guide":
                data = Render.guide(delegate)
            default:
                data = nil
            }
            guard let data else { return ["ok": false, "error": "could not render \(kind)"] }
            do {
                try data.write(to: URL(filePath: path))
            } catch {
                return ["ok": false, "error": error.localizedDescription]
            }
            return ["ok": true, "path": path]
        }
    }
#endif

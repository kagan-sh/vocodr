#if DEBUG
    import AppKit
    import Foundation

    final class FakeElement: DesktopElement, @unchecked Sendable {
        let id: Int

        init(id: Int) {
            self.id = id
        }
    }

    final class HeadlessDesktop: Desktop, @unchecked Sendable {
        private struct Node {
            var attributes: [String: DesktopValue] = [:]
            var children: [Int] = []
            var parent: Int?
            var window: Int?
            var tab: Int?
            var app: pid_t?
            var refusesFocus = false
            var caret: CGRect?
        }

        private static let role = kAXRoleAttribute as String
        private static let title = kAXTitleAttribute as String
        private static let description = kAXDescriptionAttribute as String
        private static let selected = kAXSelectedAttribute as String
        private static let valueKey = kAXValueAttribute as String
        private static let childrenKey = kAXChildrenAttribute as String
        private static let focusedWindow = kAXFocusedWindowAttribute as String
        private static let focusedUI = kAXFocusedUIElementAttribute as String
        private static let position = kAXPositionAttribute as String
        private static let sizeKey = kAXSizeAttribute as String
        private static let rangeKey = kAXSelectedTextRangeAttribute as String
        private static let tabRoles: Set<String> = [kAXRowRole, kAXRadioButtonRole, kAXCellRole]
        private static let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

        private let lock = NSLock()
        private var nextID = 1
        private var nodes: [Int: Node] = [:]
        private var roots: [pid_t: Int] = [:]
        private var apps: [pid_t: DesktopApp] = [:]
        private var front: pid_t?
        private var focusedWindowID: [pid_t: Int] = [:]
        private var focusedFieldID: [pid_t: Int] = [:]
        private var windowFrames: [Int: CGRect] = [:]
        private var secure = false
        private var lastKeyAge = Double.infinity
        private var accessibilityTrust = true
        var pasteboard: NSPasteboard?
        private var frontAfterPaste: pid_t?
        var events: HeadlessEvents?

        @discardableResult
        func addApp(name: String, bundleIdentifier: String? = nil, bundleURL: URL? = nil) -> pid_t {
            lock.lock()
            defer { lock.unlock() }
            let pid = pid_t(5000 + apps.count + 1)
            let id = takeID()
            nodes[id] = Node(attributes: [Self.role: .string(kAXApplicationRole as String)], app: pid)
            roots[pid] = id
            apps[pid] = DesktopApp(
                processID: pid, name: name, bundleIdentifier: bundleIdentifier, bundleURL: bundleURL, isCurrent: false)
            return pid
        }

        @discardableResult
        func addWindow(app: pid_t, title: String, frame: CGRect = CGRect(x: 100, y: 100, width: 600, height: 400))
            -> Int
        {
            lock.lock()
            defer { lock.unlock() }
            guard let root = roots[app] else { return 0 }
            let id = add(
                Node(
                    attributes: [
                        Self.role: .string(kAXWindowRole as String), Self.title: .string(title),
                        Self.position: .point(frame.origin), Self.sizeKey: .size(frame.size),
                    ]), parent: root, window: nil, app: app)
            windowFrames[id] = frame
            if focusedWindowID[app] == nil { focusedWindowID[app] = id }
            return id
        }

        @discardableResult
        func addTab(
            app: pid_t, window: Int, title: String, selected: Bool? = nil,
            role: String = kAXRowRole as String, value: Int? = nil
        ) -> Int {
            lock.lock()
            defer { lock.unlock() }
            var attributes: [String: DesktopValue] = [
                Self.role: .string(role), Self.title: .string(title), Self.description: .string(title),
            ]
            if let selected { attributes[Self.selected] = .bool(selected) }
            if let value { attributes[Self.valueKey] = .int(value) }
            return add(Node(attributes: attributes), parent: window, window: window, app: app)
        }

        @discardableResult
        func addField(
            app: pid_t, window: Int, title: String, role: String = kAXTextFieldRole as String,
            frame: CGRect = CGRect(x: 120, y: 140, width: 300, height: 24), secure: Bool = false,
            tab: Int? = nil
        ) -> Int {
            lock.lock()
            defer { lock.unlock() }
            var attributes: [String: DesktopValue] = [
                Self.role: .string(role), Self.title: .string(title), Self.description: .string(title),
                Self.position: .point(frame.origin), Self.sizeKey: .size(frame.size),
                Self.rangeKey: .range(TextRange(location: 0, length: 0)),
            ]
            if secure { attributes[kAXSubroleAttribute as String] = .string(kAXSecureTextFieldSubrole as String) }
            let id = add(Node(attributes: attributes), parent: window, window: window, app: app)
            nodes[id]?.caret = frame
            nodes[id]?.tab = tab
            return id
        }

        func setFrontApp(_ app: pid_t?) { locked { front = app } }
        func setFrontAppAfterPaste(_ app: pid_t) { locked { frontAfterPaste = app } }

        func selectTab(_ id: Int) {
            locked { selectTabLocked(id) }
        }

        private func isSelectedLocked(_ id: Int) -> Bool {
            guard let node = nodes[id] else { return false }
            if case .bool(true)? = node.attributes[Self.selected] { return true }
            if case .int(1)? = node.attributes[Self.valueKey] { return true }
            return false
        }

        private func selectTabLocked(_ id: Int) {
            guard let window = nodes[id]?.window else { return }
            for child in nodes[window]?.children ?? [] {
                guard let role = nodes[child]?.attributes[Self.role], case .string(let name) = role,
                    Self.tabRoles.contains(name)
                else { continue }
                nodes[child]?.attributes[Self.selected] = .bool(child == id)
                if nodes[child]?.attributes[Self.valueKey] != nil {
                    nodes[child]?.attributes[Self.valueKey] = .int(child == id ? 1 : 0)
                }
            }
            if case .string(let title)? = nodes[id]?.attributes[Self.title] {
                nodes[window]?.attributes[Self.title] = .string(title)
            }
            events?.add("tab", ["id": id])
        }

        func closeField(_ id: Int) {
            locked {
                guard let node = nodes[id] else { return }
                for app in apps.keys where focusedFieldID[app] == id { focusedFieldID[app] = nil }
                nodes[node.parent ?? -1]?.children.removeAll { $0 == id }
                nodes[id] = nil
            }
        }

        func setRefusesFocus(_ id: Int, _ refuses: Bool) { locked { nodes[id]?.refusesFocus = refuses } }

        @discardableResult
        func focus(_ id: Int) -> Bool {
            locked {
                guard let node = nodes[id], !node.refusesFocus, let app = node.app, let window = node.window
                else { return false }
                if let tab = node.tab, !isSelectedLocked(tab) { selectTabLocked(tab) }
                focusedFieldID[app] = id
                focusedWindowID[app] = window
                return true
            }
        }
        func setSecureInput(_ on: Bool) { locked { secure = on } }
        func setLastKeyAge(_ age: Double) { locked { lastKeyAge = age } }
        func setAccessibilityTrusted(_ trusted: Bool) { locked { accessibilityTrust = trusted } }

        func frontApp() -> DesktopApp? { locked { front.flatMap { apps[$0] } } }

        func activate(_ app: DesktopApp) {
            locked { if apps[app.processID] != nil { front = app.processID } }
        }

        func isTerminated(_ app: DesktopApp) -> Bool { locked { apps[app.processID] == nil } }

        func root(_ processID: pid_t, timeout: Bool) -> any DesktopElement {
            FakeElement(id: locked { roots[processID] ?? 0 })
        }

        func read(_ element: any DesktopElement, _ attribute: String, timeout: Bool) -> DesktopValue? {
            guard let id = (element as? FakeElement)?.id else { return nil }
            return locked { nodes[id] == nil ? nil : readLocked(id, attribute) }
        }

        func multiple(_ element: any DesktopElement, _ attributes: [String]) -> [DesktopValue?]? {
            guard let id = (element as? FakeElement)?.id, id != 0 else { return nil }
            return locked { nodes[id] == nil ? nil : attributes.map { readLocked(id, $0) } }
        }

        func set(_ element: any DesktopElement, _ attribute: String, to value: Bool) -> Bool {
            guard let id = (element as? FakeElement)?.id else { return false }
            return locked {
                guard let node = nodes[id] else { return false }
                if attribute == kAXFocusedAttribute as String {
                    guard value, let app = node.app, let window = node.window, !node.refusesFocus else { return false }
                    if let tab = node.tab, !isSelectedLocked(tab) { return false }
                    focusedFieldID[app] = id
                    focusedWindowID[app] = window
                    return true
                }
                if attribute == kAXMainAttribute as String, let app = node.app {
                    focusedWindowID[app] = id
                    return true
                }
                return false
            }
        }

        func perform(_ element: any DesktopElement, _ action: String) {
            guard let id = (element as? FakeElement)?.id else { return }
            locked {
                guard let node = nodes[id] else { return }
                if action == kAXRaiseAction as String, let app = node.app, node.window == nil {
                    focusedWindowID[app] = id
                } else if action == kAXPressAction as String, case .string(let role)? = node.attributes[Self.role],
                    Self.tabRoles.contains(role)
                {
                    selectTabLocked(id)
                }
            }
        }

        func isInvalid(_ element: any DesktopElement) -> Bool {
            guard let id = (element as? FakeElement)?.id else { return true }
            return locked { nodes[id] == nil }
        }

        func bounds(_ element: any DesktopElement, range: TextRange) -> CGRect? {
            guard let id = (element as? FakeElement)?.id else { return nil }
            return locked { nodes[id]?.caret }
        }

        func same(_ first: any DesktopElement, _ second: any DesktopElement) -> Bool {
            (first as? FakeElement)?.id == (second as? FakeElement)?.id
        }

        func windows() -> [DesktopWindow] {
            locked {
                windowFrames.compactMap { id, frame in
                    nodes[id]?.app.map { DesktopWindow(id: UInt32(id), owner: $0, frame: frame) }
                }
            }
        }

        func screens() -> [DesktopScreen] {
            [DesktopScreen(frame: Self.screen, visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875))]
        }

        var mainDisplayHeight: CGFloat { Self.screen.height }
        var reduceMotion: Bool { false }
        func secondsSinceLastKey() -> Double { locked { lastKeyAge } }
        var secureInput: Bool { locked { secure } }
        var accessibilityTrusted: Bool { locked { accessibilityTrust } }

        func requestAccessibility() -> Bool {
            events?.add("accessibility", ["prompt": true])
            return locked { accessibilityTrust }
        }

        func paste() {
            let board = pasteboard
            let items = board?.pasteboardItems ?? []
            var text: String?
            var files: [String] = []
            for item in items {
                if let words = item.string(forType: .string) { text = words }
                let type = NSPasteboard.PasteboardType("public.file-url")
                if let data = item.data(forType: type), let string = String(data: data, encoding: .utf8) {
                    files.append(URL(string: string)?.path(percentEncoded: false) ?? string)
                }
            }
            let place = locked { placeLocked() }
            events?.add("paste", ["where": place, "text": text ?? "", "files": files])
            locked { front = frontAfterPaste ?? front }
        }

        func pressReturn() {
            let place = locked { placeLocked() }
            events?.add("return", ["where": place])
        }

        private func placeLocked() -> String {
            guard let appID = front, let app = apps[appID] else { return "" }
            var parts = [app.name ?? "App"]
            let window = focusedWindowID[appID]
            if let window, let children = nodes[window]?.children {
                if let tab = children.compactMap({ nodes[$0] }).first(where: {
                    if case .bool(true)? = $0.attributes[Self.selected] { return true }
                    return false
                }), case .string(let title)? = tab.attributes[Self.title] {
                    parts.append(title)
                }
            }
            if let field = focusedFieldID[appID], let node = nodes[field] {
                if case .string(let title)? = node.attributes[Self.title], !title.isEmpty {
                    parts.append(title)
                }
            }
            return parts.joined(separator: " · ")
        }

        private func takeID() -> Int {
            defer { nextID += 1 }
            return nextID
        }

        private func add(_ node: Node, parent: Int?, window: Int?, app: pid_t?) -> Int {
            let id = takeID()
            var node = node
            node.parent = parent
            node.window = window
            node.app = app
            nodes[id] = node
            nodes[parent ?? -1]?.children.append(id)
            return id
        }

        private func readLocked(_ id: Int, _ attribute: String) -> DesktopValue? {
            guard let node = nodes[id] else { return nil }
            if attribute == Self.childrenKey { return .elements(node.children.map(FakeElement.init)) }
            if let app = node.app, roots[app] == id {
                if attribute == Self.focusedWindow, let window = focusedWindowID[app] {
                    return .element(FakeElement(id: window))
                }
                if attribute == Self.focusedUI, let field = focusedFieldID[app] {
                    return .element(FakeElement(id: field))
                }
            }
            return node.attributes[attribute]
        }

        private func locked<T>(_ body: () -> T) -> T {
            lock.lock()
            defer { lock.unlock() }
            return body()
        }
    }
#endif

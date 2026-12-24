import AppKit
import ApplicationServices
import VocodrCore

@MainActor
struct FocusedField {
    nonisolated private static let messagingTimeout: Float = 0.25
    private static let focusWait: Duration = .seconds(1)
    private static let focusPoll: Duration = .milliseconds(20)
    private static let postedKeysLandWithin: Duration = .milliseconds(200)

    let app: NSRunningApplication
    private let root: AXUIElement
    private let window: AXUIElement?
    private let element: AXUIElement?
    private let role: String?
    private let tab: Task<LockedTab?, Never>

    static func current() -> FocusedField? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, messagingTimeout)
        let window = element(root, kAXFocusedWindowAttribute, timeout: true)
        let field = element(root, kAXFocusedUIElementAttribute, timeout: true).flatMap {
            string($0, kAXSubroleAttribute) == kAXSecureTextFieldSubrole ? nil : $0
        }
        return FocusedField(
            app: app, root: root, window: window, element: field, role: field.flatMap { string($0, kAXRoleAttribute) },
            tab: Task { [processID = app.processIdentifier] in await LockedTab.find(in: processID) })
    }

    var name: LockName {
        let place =
            element.flatMap { field in
                [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].lazy
                    .compactMap { Self.string(field, $0) }.first { !$0.isEmpty }
            } ?? windowTitle
        return LockName(app: app.localizedName ?? "App", place: place, processID: app.processIdentifier)
    }

    var windowTitle: String? { window.flatMap { Self.string($0, kAXTitleAttribute) } }

    func isGone() async -> Bool {
        if app.isTerminated || window.map(Self.isInvalid) == true { return true }
        guard let element, Self.isInvalid(element) else { return false }
        return await tab.value == nil
    }

    func isFocused() async -> Bool {
        guard NSWorkspace.shared.frontmostApplication == app,
            matches(window, attribute: kAXFocusedWindowAttribute)
        else { return false }
        guard let tab = await tab.value else { return matches(element, attribute: kAXFocusedUIElementAttribute) }
        guard await tab.isOpen() else { return false }
        return matches(element, attribute: kAXFocusedUIElementAttribute) || tabMadeANewField
    }

    private var tabMadeANewField: Bool {
        guard let element, Self.isInvalid(element) else { return false }
        return Self.element(root, kAXFocusedUIElementAttribute, timeout: false)
            .flatMap { Self.string($0, kAXRoleAttribute) } == role
    }

    func focus() async -> Bool {
        guard !app.isTerminated else { return false }
        app.activate()
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        if let tab = await tab.value, await !tab.isOpen() { await tab.open() }
        if let element, NSWorkspace.shared.frontmostApplication == app {
            AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }
        let deadline = ContinuousClock.now + Self.focusWait
        while await !isFocused() {
            guard ContinuousClock.now < deadline, (try? await Task.sleep(for: Self.focusPoll)) != nil else {
                return false
            }
            if let element, NSWorkspace.shared.frontmostApplication == app {
                AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
        }
        return true
    }

    func findTab() async {
        _ = await tab.value
    }

    func handBack(to previous: FocusedField?, waitForKeys: Bool) async {
        guard let previous, !previous.app.isTerminated, NSWorkspace.shared.frontmostApplication == app else { return }
        if waitForKeys { try? await Task.sleep(for: Self.postedKeysLandWithin) }
        guard NSWorkspace.shared.frontmostApplication == app else { return }
        _ = await previous.focus()
    }

    private func matches(_ locked: AXUIElement?, attribute: String) -> Bool {
        guard let locked else { return true }
        return Self.element(root, attribute, timeout: false).map { CFEqual(locked, $0) } ?? false
    }

    nonisolated static func element(_ parent: AXUIElement, _ attribute: String, timeout: Bool) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        let element = unsafeDowncast(value, to: AXUIElement.self)
        if timeout { AXUIElementSetMessagingTimeout(element, messagingTimeout) }
        return element
    }

    nonisolated static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    nonisolated static func isInvalid(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }
}

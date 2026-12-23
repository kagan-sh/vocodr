import AppKit
import ApplicationServices
import VocodrCore

@MainActor
struct FocusedField {
    nonisolated private static let messagingTimeout: Float = 0.25
    private static let focusWait: Duration = .milliseconds(400)
    private static let focusPoll: Duration = .milliseconds(20)
    private static let postedKeysLandWithin: Duration = .milliseconds(200)

    let app: NSRunningApplication
    private let root: AXUIElement
    private let window: AXUIElement?
    private let element: AXUIElement?

    static func current() -> FocusedField? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, messagingTimeout)
        return FocusedField(
            app: app,
            root: root,
            window: element(root, kAXFocusedWindowAttribute, timeout: true),
            element: element(root, kAXFocusedUIElementAttribute, timeout: true).flatMap {
                string($0, kAXSubroleAttribute) == kAXSecureTextFieldSubrole ? nil : $0
            }
        )
    }

    var name: LockName {
        let place =
            element.flatMap { field in
                [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].lazy
                    .compactMap { Self.string(field, $0) }.first { !$0.isEmpty }
            } ?? window.flatMap { Self.string($0, kAXTitleAttribute) }
        return LockName(app: app.localizedName ?? "App", place: place, processID: app.processIdentifier)
    }

    var isGone: Bool {
        app.isTerminated || window.map(Self.isInvalid) == true || element.map(Self.isInvalid) == true
    }

    var isFocused: Bool {
        guard NSWorkspace.shared.frontmostApplication == app else { return false }
        return matches(window, attribute: kAXFocusedWindowAttribute)
            && matches(element, attribute: kAXFocusedUIElementAttribute)
    }

    func focus() async -> Bool {
        guard !app.isTerminated else { return false }
        app.activate()
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        }
        if let element, NSWorkspace.shared.frontmostApplication == app {
            AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        }
        let deadline = ContinuousClock.now + Self.focusWait
        while !isFocused {
            guard ContinuousClock.now < deadline, (try? await Task.sleep(for: Self.focusPoll)) != nil else {
                return false
            }
            if let element, NSWorkspace.shared.frontmostApplication == app {
                AXUIElementSetAttributeValue(element, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
        }
        return true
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

    private static func isInvalid(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }
}

import AppKit
import ApplicationServices
import VocodrCore

@MainActor
struct FocusedField {
    private static let messagingTimeout: Float = 0.25
    private static let focusWait: Duration = .milliseconds(400)
    private static let focusPoll: Duration = .milliseconds(20)
    private static let postedKeysLandWithin: Duration = .milliseconds(200)

    let app: NSRunningApplication
    private let window: AXUIElement?
    private let element: AXUIElement?

    static func current() -> FocusedField? {
        guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return nil }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, messagingTimeout)
        return FocusedField(
            app: app,
            window: element(root, kAXFocusedWindowAttribute),
            element: element(root, kAXFocusedUIElementAttribute).flatMap { isSecure($0) ? nil : $0 }
        )
    }

    var name: LockName {
        let place =
            element.flatMap { field in
                [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].lazy
                    .compactMap { Self.string(field, $0) }.first { !$0.isEmpty }
            } ?? window.flatMap { Self.string($0, kAXTitleAttribute) }
        return LockName(app: app.localizedName ?? "App", place: place)
    }

    var isGone: Bool {
        app.isTerminated || [window, element].contains { $0.map(Self.isInvalid) ?? false }
    }

    var isFocused: Bool {
        guard NSWorkspace.shared.frontmostApplication == app else { return false }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, Self.messagingTimeout)
        return Self.matches(window, Self.element(root, kAXFocusedWindowAttribute))
            && Self.matches(element, Self.element(root, kAXFocusedUIElementAttribute))
    }

    func focus() async -> Bool {
        app.activate()
        if let window {
            AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
            AXUIElementPerformAction(window, kAXRaiseAction as CFString)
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

    func handBack(to previous: FocusedField?) async {
        try? await Task.sleep(for: Self.postedKeysLandWithin)
        guard let previous, NSWorkspace.shared.frontmostApplication == app else { return }
        _ = await previous.focus()
    }

    private static func matches(_ locked: AXUIElement?, _ focused: AXUIElement?) -> Bool {
        guard let locked else { return true }
        return focused.map { CFEqual(locked, $0) } ?? false
    }

    private static func element(_ parent: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(parent, attribute as CFString, &value) == .success,
            let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        let element = unsafeDowncast(value, to: AXUIElement.self)
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        return element
    }

    private static func string(_ element: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func isSecure(_ element: AXUIElement) -> Bool {
        string(element, kAXSubroleAttribute) == kAXSecureTextFieldSubrole
    }

    private static func isInvalid(_ element: AXUIElement) -> Bool {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }
}

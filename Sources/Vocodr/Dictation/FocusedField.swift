import ApplicationServices
import Foundation
import VocodrCore

@MainActor
struct FocusedField {
    let app: DesktopApp
    private let root: any DesktopElement
    private let window: (any DesktopElement)?
    private let element: (any DesktopElement)?
    private let role: String?
    private let tab: Task<LockedTab?, Never>

    private static var desktop: any Desktop { DesktopHost.shared.current }
    private static let focusWait: Duration = .seconds(1)
    private static let focusPoll: Duration = .milliseconds(20)
    private static let postedKeysLandWithin: Duration = .milliseconds(200)

    static func current() -> FocusedField? {
        let desktop = Self.desktop
        guard let app = desktop.frontApp(), !app.isCurrent else { return nil }
        let root = desktop.root(app.processID, timeout: true)
        let window = element(root, kAXFocusedWindowAttribute as String, timeout: true)
        let field = element(root, kAXFocusedUIElementAttribute as String, timeout: true).flatMap {
            string($0, kAXSubroleAttribute as String) == kAXSecureTextFieldSubrole ? nil : $0
        }
        return FocusedField(
            app: app, root: root, window: window, element: field,
            role: field.flatMap { string($0, kAXRoleAttribute as String) },
            tab: Task { await LockedTab.find(in: app.processID) })
    }

    var name: LockName {
        let place =
            element.flatMap { field in
                [kAXTitleAttribute, kAXDescriptionAttribute, kAXPlaceholderValueAttribute].lazy
                    .compactMap { Self.string(field, $0) }.first { !$0.isEmpty }
            } ?? windowTitle
        return LockName(app: app.name ?? "App", place: place, processID: app.processID)
    }

    var windowTitle: String? { window.flatMap { Self.string($0, kAXTitleAttribute) } }

    func isGone() async -> Bool {
        let desktop = Self.desktop
        if desktop.isTerminated(app) || window.map(desktop.isInvalid) == true { return true }
        guard let element, desktop.isInvalid(element) else { return false }
        return await tab.value == nil
    }

    func isFocused() async -> Bool {
        let desktop = Self.desktop
        guard desktop.frontApp()?.processID == app.processID,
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
        let desktop = Self.desktop
        guard !desktop.isTerminated(app) else { return false }
        desktop.activate(app)
        if let window {
            _ = desktop.set(window, kAXMainAttribute, to: true)
            desktop.perform(window, kAXRaiseAction as String)
        }
        if let tab = await tab.value, await !tab.isOpen() { await tab.open() }
        if let element, desktop.frontApp()?.processID == app.processID {
            _ = desktop.set(element, kAXFocusedAttribute, to: true)
        }
        let deadline = ContinuousClock.now + Self.focusWait
        while await !isFocused() {
            guard ContinuousClock.now < deadline, (try? await Task.sleep(for: Self.focusPoll)) != nil else {
                return false
            }
            if let element, desktop.frontApp()?.processID == app.processID {
                _ = desktop.set(element, kAXFocusedAttribute, to: true)
            }
        }
        return true
    }

    func findTab() async {
        _ = await tab.value
    }

    func handBack(to previous: FocusedField?, waitForKeys: Bool) async {
        let desktop = Self.desktop
        guard let previous, !desktop.isTerminated(previous.app), desktop.frontApp()?.processID == app.processID else {
            return
        }
        if waitForKeys { try? await Task.sleep(for: Self.postedKeysLandWithin) }
        guard desktop.frontApp()?.processID == app.processID else { return }
        _ = await previous.focus()
    }

    private func matches(_ locked: (any DesktopElement)?, attribute: String) -> Bool {
        guard let locked else { return true }
        let desktop = Self.desktop
        return desktop.read(root, attribute, timeout: false).flatMap { value -> (any DesktopElement)? in
            if case .element(let element) = value { return element }
            return nil
        }.map { desktop.same(locked, $0) } ?? false
    }

    nonisolated static func element(
        _ parent: any DesktopElement, _ attribute: String, timeout: Bool
    ) -> (any DesktopElement)? {
        guard case .element(let element)? = DesktopHost.shared.current.read(parent, attribute, timeout: timeout)
        else { return nil }
        return element
    }

    nonisolated static func string(_ element: any DesktopElement, _ attribute: String) -> String? {
        guard case .string(let value)? = DesktopHost.shared.current.read(element, attribute, timeout: false) else {
            return nil
        }
        return value
    }

    nonisolated static func isInvalid(_ element: any DesktopElement) -> Bool {
        DesktopHost.shared.current.isInvalid(element)
    }
}

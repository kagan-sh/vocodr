import ApplicationServices
import Foundation

struct LockedTab: Sendable {
    private static let roles: Set = [kAXRowRole, kAXRadioButtonRole, kAXCellRole]
    private static let mostElements = 600
    private static let searchLimit: Duration = .seconds(4)

    private let window: any DesktopElement
    private let item: any DesktopElement
    private let title: String

    @concurrent
    static func find(in processID: pid_t) async -> LockedTab? {
        let desktop = DesktopHost.shared.current
        let app = desktop.root(processID, timeout: false)
        guard let window = FocusedField.element(app, kAXFocusedWindowAttribute as String, timeout: true),
            let shown = FocusedField.string(window, kAXTitleAttribute as String)
        else { return nil }
        return search(window) { shown.contains($1) && isSelected($0) }
            .map { LockedTab(window: window, item: $0, title: $1) }
    }

    @concurrent
    func isOpen() async -> Bool {
        live().map(Self.isSelected) ?? false
    }

    @concurrent
    func open() async {
        if let item = live() {
            DesktopHost.shared.current.perform(item, kAXPressAction as String)
        }
    }

    private func live() -> (any DesktopElement)? {
        FocusedField.isInvalid(item) ? Self.search(window) { $1 == title }?.item : item
    }

    private static func search(
        _ window: any DesktopElement, for isMatch: (any DesktopElement, String) -> Bool
    ) -> (item: any DesktopElement, title: String)? {
        let desktop = DesktopHost.shared.current
        let deadline = ContinuousClock.now + searchLimit
        var queue = [window]
        var next = 0
        while next < min(queue.count, mostElements), ContinuousClock.now < deadline {
            let element = queue[next]
            next += 1
            let attributes = [
                kAXRoleAttribute as String, kAXTitleAttribute as String, kAXDescriptionAttribute as String,
                kAXChildrenAttribute as String,
            ]
            guard let values = desktop.multiple(element, attributes), values.count == attributes.count else {
                continue
            }
            if case .string(let role)? = values[0], roles.contains(role),
                let title = values[1...2].lazy.compactMap({ value -> String? in
                    if case .string(let title)? = value { return title }
                    return nil
                }).first(where: { !$0.isEmpty }),
                isMatch(element, title)
            {
                return (element, title)
            }
            if case .elements(let children)? = values[3] { queue += children }
        }
        return nil
    }

    private static func isSelected(_ item: any DesktopElement) -> Bool {
        let desktop = DesktopHost.shared.current
        return selected(desktop.read(item, kAXSelectedAttribute as String, timeout: false))
            || selected(desktop.read(item, kAXValueAttribute as String, timeout: false))
    }

    private static func selected(_ value: DesktopValue?) -> Bool {
        if case .bool(true)? = value { return true }
        if case .int(1)? = value { return true }
        return false
    }
}

@preconcurrency import ApplicationServices

struct LockedTab: Sendable {
    private static let roles: Set = [kAXRowRole, kAXRadioButtonRole, kAXCellRole]
    private static let mostElements = 600
    private static let searchLimit: Duration = .seconds(4)

    private let window: AXUIElement
    private let item: AXUIElement
    private let title: String

    @concurrent
    static func find(in processID: pid_t) async -> LockedTab? {
        let app = AXUIElementCreateApplication(processID)
        guard let window = FocusedField.element(app, kAXFocusedWindowAttribute, timeout: true),
            let shown = FocusedField.string(window, kAXTitleAttribute)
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
        if let item = live() { AXUIElementPerformAction(item, kAXPressAction as CFString) }
    }

    private func live() -> AXUIElement? {
        FocusedField.isInvalid(item) ? Self.search(window) { $1 == title }?.item : item
    }

    private static func search(
        _ window: AXUIElement, for isMatch: (AXUIElement, String) -> Bool
    ) -> (item: AXUIElement, title: String)? {
        let deadline = ContinuousClock.now + searchLimit
        var queue = [window]
        var next = 0
        while next < min(queue.count, mostElements), ContinuousClock.now < deadline {
            let element = queue[next]
            next += 1
            let attributes = [kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXChildrenAttribute]
            var reply: CFArray?
            AXUIElementCopyMultipleAttributeValues(element, attributes as CFArray, [], &reply)
            guard let values = reply as? [AnyObject], values.count == attributes.count else { continue }
            if let role = values[0] as? String, roles.contains(role),
                let title = values[1...2].lazy.compactMap({ $0 as? String }).first(where: { !$0.isEmpty }),
                isMatch(element, title)
            {
                return (element, title)
            }
            queue += values[3] as? [AXUIElement] ?? []
        }
        return nil
    }

    private static func isSelected(_ item: AXUIElement) -> Bool {
        value(item, kAXSelectedAttribute) as? Bool == true || value(item, kAXValueAttribute) as? Int == 1
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }
}

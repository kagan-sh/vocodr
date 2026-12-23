import AppKit
import ApplicationServices
import VocodrCore

struct TypingPlace: Sendable {
    private static let fieldRoles = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole]

    let field: CGRect
    let caret: CGRect?
    private let processID: pid_t
    private let window: CGWindowID
    private let title: String?

    @concurrent
    static func find(in processID: pid_t) async -> TypingPlace? {
        guard let window = windows().first(where: { $0.owner == processID }) else { return nil }
        let root = AXUIElementCreateApplication(processID)
        let focused = FocusedField.element(root, kAXFocusedUIElementAttribute, timeout: true).flatMap {
            fieldRoles.contains(FocusedField.string($0, kAXRoleAttribute) ?? "") ? $0 : nil
        }
        return TypingPlace(
            field: focused.flatMap(frame) ?? SquarePerch.likelyField(in: window.frame), caret: focused.flatMap(caret),
            processID: processID, window: window.id, title: title(of: root))
    }

    @concurrent
    func isShowing() async -> Bool {
        let middle = CGPoint(x: field.midX, y: field.midY)
        return Self.windows().first { $0.frame.contains(middle) }?.id == window
            && Self.title(of: AXUIElementCreateApplication(processID)) == title
    }

    private static func windows() -> [(id: CGWindowID, owner: pid_t, frame: CGRect)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        return (list as? [[CFString: Any]] ?? []).compactMap { window in
            guard window[kCGWindowLayer] as? Int == 0, let id = window[kCGWindowNumber] as? CGWindowID,
                let owner = window[kCGWindowOwnerPID] as? pid_t,
                let frame = (window[kCGWindowBounds] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { return nil }
            return (id, owner, flipped(frame))
        }
    }

    private static func title(of root: AXUIElement) -> String? {
        FocusedField.element(root, kAXFocusedWindowAttribute, timeout: true).flatMap {
            FocusedField.string($0, kAXTitleAttribute)
        }
    }

    private static func frame(of field: AXUIElement) -> CGRect? {
        var position: CFTypeRef?
        var size: CFTypeRef?
        var frame = CGRect.zero
        guard AXUIElementCopyAttributeValue(field, kAXPositionAttribute as CFString, &position) == .success,
            AXUIElementCopyAttributeValue(field, kAXSizeAttribute as CFString, &size) == .success,
            let position, let size, CFGetTypeID(position) == AXValueGetTypeID(),
            CFGetTypeID(size) == AXValueGetTypeID(),
            AXValueGetValue(unsafeDowncast(position, to: AXValue.self), .cgPoint, &frame.origin),
            AXValueGetValue(unsafeDowncast(size, to: AXValue.self), .cgSize, &frame.size), !frame.isEmpty
        else { return nil }
        return flipped(frame)
    }

    private static func caret(in field: AXUIElement) -> CGRect? {
        var range: CFTypeRef?
        var bounds: CFTypeRef?
        var caret = CGRect.zero
        guard AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &range) == .success,
            let range,
            AXUIElementCopyParameterizedAttributeValue(
                field, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
            let bounds, CFGetTypeID(bounds) == AXValueGetTypeID(),
            AXValueGetValue(unsafeDowncast(bounds, to: AXValue.self), .cgRect, &caret), caret.height > 0
        else { return nil }
        return flipped(caret)
    }

    private static func flipped(_ frame: CGRect) -> CGRect {
        var frame = frame
        frame.origin.y = CGDisplayBounds(CGMainDisplayID()).height - frame.maxY
        return frame
    }
}

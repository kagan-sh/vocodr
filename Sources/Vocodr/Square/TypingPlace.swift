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
        let desktop = DesktopHost.shared.current
        guard let window = windows(desktop).first(where: { $0.owner == processID }) else { return nil }
        let root = desktop.root(processID, timeout: false)
        let focused = FocusedField.element(root, kAXFocusedUIElementAttribute as String, timeout: true).flatMap {
            fieldRoles.contains(FocusedField.string($0, kAXRoleAttribute as String) ?? "") ? $0 : nil
        }
        return TypingPlace(
            field: focused.flatMap { frame(of: $0, desktop) } ?? SquarePerch.likelyField(in: window.frame),
            caret: focused.flatMap { caret(in: $0, desktop) },
            processID: processID, window: window.id, title: title(of: root, desktop))
    }

    @concurrent
    func isShowing() async -> Bool {
        let desktop = DesktopHost.shared.current
        let middle = CGPoint(x: field.midX, y: field.midY)
        return Self.windows(desktop).first { $0.frame.contains(middle) }?.id == window
            && Self.title(of: desktop.root(processID, timeout: false), desktop) == title
    }

    private static func windows(_ desktop: any Desktop) -> [(id: CGWindowID, owner: pid_t, frame: CGRect)] {
        let height = desktop.mainDisplayHeight
        return desktop.windows().map { (id: CGWindowID($0.id), owner: $0.owner, frame: flipped($0.frame, height)) }
    }

    private static func title(of root: any DesktopElement, _ desktop: any Desktop) -> String? {
        FocusedField.element(root, kAXFocusedWindowAttribute as String, timeout: true).flatMap {
            FocusedField.string($0, kAXTitleAttribute as String)
        }
    }

    private static func frame(of field: any DesktopElement, _ desktop: any Desktop) -> CGRect? {
        guard case .point(let origin)? = desktop.read(field, kAXPositionAttribute as String, timeout: false),
            case .size(let size)? = desktop.read(field, kAXSizeAttribute as String, timeout: false),
            size.width > 0, size.height > 0
        else { return nil }
        return flipped(CGRect(origin: origin, size: size), desktop.mainDisplayHeight)
    }

    private static func caret(in field: any DesktopElement, _ desktop: any Desktop) -> CGRect? {
        guard
            case .range(let range)? = desktop.read(
                field, kAXSelectedTextRangeAttribute as String, timeout: false),
            let bounds = desktop.bounds(field, range: range), bounds.height > 0
        else { return nil }
        return flipped(bounds, desktop.mainDisplayHeight)
    }

    private static func flipped(_ frame: CGRect, _ height: CGFloat) -> CGRect {
        var frame = frame
        frame.origin.y = height - frame.maxY
        return frame
    }
}

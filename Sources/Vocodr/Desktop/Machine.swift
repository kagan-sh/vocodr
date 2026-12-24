import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Synchronization
import VocodrCore

protocol DesktopElement: AnyObject, Sendable {}

struct DesktopApp: Equatable, Hashable, Sendable {
    let processID: pid_t
    let name: String?
    let bundleIdentifier: String?
    let bundleURL: URL?
    let isCurrent: Bool
}

struct DesktopWindow: Equatable, Sendable {
    let id: UInt32
    let owner: pid_t
    let frame: CGRect
}

struct DesktopScreen: Equatable, Sendable {
    let frame: CGRect
    let visibleFrame: CGRect
}

struct TextRange: Equatable, Sendable {
    let location: Int
    let length: Int
}

enum DesktopValue: Sendable {
    case string(String)
    case bool(Bool)
    case int(Int)
    case element(any DesktopElement)
    case elements([any DesktopElement])
    case point(CGPoint)
    case size(CGSize)
    case rect(CGRect)
    case range(TextRange)
}

protocol Desktop: Sendable {
    func frontApp() -> DesktopApp?
    func activate(_ app: DesktopApp)
    func isTerminated(_ app: DesktopApp) -> Bool
    func root(_ processID: pid_t, timeout: Bool) -> any DesktopElement
    func read(_ element: any DesktopElement, _ attribute: String, timeout: Bool) -> DesktopValue?
    func multiple(_ element: any DesktopElement, _ attributes: [String]) -> [DesktopValue?]?
    func set(_ element: any DesktopElement, _ attribute: String, to value: Bool) -> Bool
    func perform(_ element: any DesktopElement, _ action: String)
    func isInvalid(_ element: any DesktopElement) -> Bool
    func bounds(_ element: any DesktopElement, range: TextRange) -> CGRect?
    func same(_ first: any DesktopElement, _ second: any DesktopElement) -> Bool
    func windows() -> [DesktopWindow]
    func screens() -> [DesktopScreen]
    var mainDisplayHeight: CGFloat { get }
    var reduceMotion: Bool { get }
    func secondsSinceLastKey() -> Double
    var secureInput: Bool { get }
    var accessibilityTrusted: Bool { get }
    func requestAccessibility() -> Bool
    func paste()
    func pressReturn()
}

final class DesktopHost: @unchecked Sendable {
    static let shared = DesktopHost()
    private let machine = Mutex<any Desktop>(LiveDesktop())

    var current: any Desktop {
        get { machine.withLock { $0 } }
        set { machine.withLock { $0 = newValue } }
    }
}

private final class AXElement: DesktopElement, @unchecked Sendable {
    let raw: AXUIElement

    init(_ raw: AXUIElement) {
        self.raw = raw
    }
}

private struct LiveDesktop: Desktop {
    private static let messagingTimeout: Float = 0.25

    func frontApp() -> DesktopApp? {
        MainActor.assumeIsolated {
            NSWorkspace.shared.frontmostApplication.map(Self.app)
        }
    }

    func activate(_ app: DesktopApp) {
        MainActor.assumeIsolated {
            _ = NSRunningApplication(processIdentifier: app.processID)?.activate()
        }
    }

    func isTerminated(_ app: DesktopApp) -> Bool {
        MainActor.assumeIsolated {
            NSRunningApplication(processIdentifier: app.processID)?.isTerminated ?? true
        }
    }

    func root(_ processID: pid_t, timeout: Bool) -> any DesktopElement {
        let root = AXUIElementCreateApplication(processID)
        if timeout { AXUIElementSetMessagingTimeout(root, Self.messagingTimeout) }
        return AXElement(root)
    }

    func read(_ element: any DesktopElement, _ attribute: String, timeout: Bool) -> DesktopValue? {
        guard let ax = element as? AXElement else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(ax.raw, attribute as CFString, &value) == .success else { return nil }
        if timeout, let value, CFGetTypeID(value) == AXUIElementGetTypeID() {
            AXUIElementSetMessagingTimeout(unsafeDowncast(value, to: AXUIElement.self), Self.messagingTimeout)
        }
        return Self.value(value)
    }

    func multiple(_ element: any DesktopElement, _ attributes: [String]) -> [DesktopValue?]? {
        guard let ax = element as? AXElement else { return nil }
        var reply: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(ax.raw, attributes as CFArray, [], &reply) == .success,
            let values = reply as? [AnyObject], values.count == attributes.count
        else { return nil }
        return values.map(Self.value)
    }

    func set(_ element: any DesktopElement, _ attribute: String, to value: Bool) -> Bool {
        guard let ax = element as? AXElement else { return false }
        return AXUIElementSetAttributeValue(
            ax.raw, attribute as CFString, value ? kCFBooleanTrue : kCFBooleanFalse) == .success
    }

    func perform(_ element: any DesktopElement, _ action: String) {
        guard let ax = element as? AXElement else { return }
        AXUIElementPerformAction(ax.raw, action as CFString)
    }

    func isInvalid(_ element: any DesktopElement) -> Bool {
        guard let ax = element as? AXElement else { return false }
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(ax.raw, kAXRoleAttribute as CFString, &value) == .invalidUIElement
    }

    func bounds(_ element: any DesktopElement, range: TextRange) -> CGRect? {
        guard let ax = element as? AXElement else { return nil }
        var cfRange = CFRange(location: range.location, length: range.length)
        guard let parameter = AXValueCreate(.cfRange, &cfRange) else { return nil }
        var value: CFTypeRef?
        guard
            AXUIElementCopyParameterizedAttributeValue(
                ax.raw, kAXBoundsForRangeParameterizedAttribute as CFString, parameter, &value) == .success,
            let value, CFGetTypeID(value) == AXValueGetTypeID()
        else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cgRect, &rect) ? rect : nil
    }

    func same(_ first: any DesktopElement, _ second: any DesktopElement) -> Bool {
        guard let a = first as? AXElement, let b = second as? AXElement else { return false }
        return CFEqual(a.raw, b.raw)
    }

    func windows() -> [DesktopWindow] {
        let list =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
            as? [[CFString: Any]] ?? []
        return list.compactMap { window in
            guard window[kCGWindowLayer] as? Int == 0, let id = window[kCGWindowNumber] as? CGWindowID,
                let owner = window[kCGWindowOwnerPID] as? pid_t,
                let frame = (window[kCGWindowBounds] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { return nil }
            return DesktopWindow(id: id, owner: owner, frame: frame)
        }
    }

    func screens() -> [DesktopScreen] {
        MainActor.assumeIsolated {
            NSScreen.screens.map { DesktopScreen(frame: $0.frame, visibleFrame: $0.visibleFrame) }
        }
    }

    var mainDisplayHeight: CGFloat {
        CGDisplayBounds(CGMainDisplayID()).height
    }

    var reduceMotion: Bool {
        MainActor.assumeIsolated { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    }

    func secondsSinceLastKey() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }

    var secureInput: Bool {
        IsSecureEventInputEnabled()
    }

    var accessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    func requestAccessibility() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func paste() {
        Self.post(CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
    }

    func pressReturn() {
        Self.post(CGKeyCode(kVK_Return), flags: [])
    }

    private static func post(_ key: CGKeyCode, flags: CGEventFlags) {
        let source = CGEventSource(stateID: .privateState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: keyDown)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    private static func app(_ app: NSRunningApplication) -> DesktopApp {
        DesktopApp(
            processID: app.processIdentifier, name: app.localizedName, bundleIdentifier: app.bundleIdentifier,
            bundleURL: app.bundleURL, isCurrent: app == .current)
    }

    private static func value(_ raw: CFTypeRef?) -> DesktopValue? {
        guard let raw else { return nil }
        if CFGetTypeID(raw) == AXUIElementGetTypeID() {
            return .element(AXElement(unsafeDowncast(raw, to: AXUIElement.self)))
        }
        if CFGetTypeID(raw) == AXValueGetTypeID() {
            let value = unsafeDowncast(raw, to: AXValue.self)
            switch AXValueGetType(value) {
            case .cgPoint:
                var point = CGPoint.zero
                return AXValueGetValue(value, .cgPoint, &point) ? .point(point) : nil
            case .cgSize:
                var size = CGSize.zero
                return AXValueGetValue(value, .cgSize, &size) ? .size(size) : nil
            case .cgRect:
                var rect = CGRect.zero
                return AXValueGetValue(value, .cgRect, &rect) ? .rect(rect) : nil
            case .cfRange:
                var range = CFRange()
                return AXValueGetValue(value, .cfRange, &range)
                    ? .range(TextRange(location: range.location, length: range.length)) : nil
            default:
                return nil
            }
        }
        if let scalar = AttributeValue.scalar(raw) {
            switch scalar {
            case .string(let string): return .string(string)
            case .bool(let bool): return .bool(bool)
            case .int(let int): return .int(int)
            }
        }
        if let children = raw as? [AXUIElement] { return .elements(children.map(AXElement.init)) }
        return nil
    }
}

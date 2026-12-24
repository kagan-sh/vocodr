import Carbon.HIToolbox
import VocodrCore

enum HotkeyEdge {
    case press
    case release
}

@MainActor
protocol HotkeyBinding: AnyObject {
    func register(keyCode: UInt32, modifiers: Set<ShortcutModifiers>) -> OSStatus
    func unregister()
}

/// A Carbon hot key: press and release events, no permission needed. Each instance owns one `id`
/// and leaves the events of other ids to their own handlers. Each edge comes with the time the key
/// event happened, since startup (the clock of `GetCurrentEventTime`).
@MainActor
final class Hotkey {
    static var binding: @MainActor (UInt32, @escaping (HotkeyEdge, Duration) -> Void) -> any HotkeyBinding = {
        CarbonHotkey(id: $0, onEdge: $1)
    }
    private let binding: any HotkeyBinding

    init(id: UInt32, onEdge: @escaping (HotkeyEdge, Duration) -> Void) {
        binding = Self.binding(id, onEdge)
    }

    func register(_ shortcut: Shortcut) -> OSStatus {
        register(keyCode: shortcut.keyCode, modifiers: [shortcut.modifiers])
    }

    func register(keyCode: UInt32, modifiers: Set<ShortcutModifiers>) -> OSStatus {
        binding.register(keyCode: keyCode, modifiers: modifiers)
    }

    func unregister() {
        binding.unregister()
    }
}

@MainActor
private final class CarbonHotkey: HotkeyBinding {
    private let id: EventHotKeyID
    private let onEdge: (HotkeyEdge, Duration) -> Void
    private var handler: EventHandlerRef?
    private var hotKeys: [EventHotKeyRef] = []

    init(id: UInt32, onEdge: @escaping (HotkeyEdge, Duration) -> Void) {
        self.id = EventHotKeyID(signature: OSType(0x4350_5043), id: id)
        self.onEdge = onEdge
    }

    func register(keyCode: UInt32, modifiers: Set<ShortcutModifiers>) -> OSStatus {
        unregister()
        if handler == nil {
            let installed = installHandler()
            guard installed == noErr else { return installed }
        }
        var refusal = noErr
        for each in modifiers {
            var hotKey: EventHotKeyRef?
            let status = RegisterEventHotKey(
                keyCode, each.carbon, id, GetApplicationEventTarget(), 0, &hotKey)
            if let hotKey { hotKeys.append(hotKey) } else if refusal == noErr { refusal = status }
        }
        return refusal
    }

    func unregister() {
        for hotKey in hotKeys { UnregisterEventHotKey(hotKey) }
        hotKeys = []
    }

    private func installHandler() -> OSStatus {
        var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        return InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var pressed = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &pressed
                )
                let edge: HotkeyEdge = GetEventKind(event) == UInt32(kEventHotKeyPressed) ? .press : .release
                let time = Duration.seconds(GetEventTime(event))
                return MainActor.assumeIsolated {
                    let hotkey = Unmanaged<CarbonHotkey>.fromOpaque(context).takeUnretainedValue()
                    guard pressed.signature == hotkey.id.signature, pressed.id == hotkey.id.id else {
                        return OSStatus(eventNotHandledErr)
                    }
                    hotkey.onEdge(edge, time)
                    return noErr
                }
            },
            kinds.count, &kinds, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
    }
}

@MainActor
final class ShortcutSlot {
    private let hotkey: Hotkey
    private let preferences: Preferences
    private let shortcut: ReferenceWritableKeyPath<Preferences, Shortcut>
    private let other: ReferenceWritableKeyPath<Preferences, Shortcut>
    private var state: ShortcutSlotState

    init(
        id: UInt32,
        preferences: Preferences,
        shortcut: ReferenceWritableKeyPath<Preferences, Shortcut>,
        other: ReferenceWritableKeyPath<Preferences, Shortcut>,
        onEdge: @escaping (HotkeyEdge, Duration) -> Void
    ) {
        self.preferences = preferences
        self.shortcut = shortcut
        self.other = other
        state = ShortcutSlotState(preferences[keyPath: shortcut])
        hotkey = Hotkey(id: id, onEdge: onEdge)
    }

    var problem: String? { state.problem }

    func register() {
        state.record(registered: hotkey.register(state.shortcut) == noErr)
    }

    func unregister() {
        hotkey.unregister()
    }

    func rebind(to new: Shortcut) -> Bool {
        guard Shortcut.canBind(new, other: preferences[keyPath: other]), hotkey.register(new) == noErr else {
            _ = hotkey.register(state.shortcut)
            return false
        }
        state.rebind(to: new)
        preferences[keyPath: shortcut] = new
        return true
    }
}

extension ShortcutModifiers {
    fileprivate var carbon: UInt32 {
        [(Self.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)]
            .filter { contains($0.0) }
            .reduce(0) { $0 | UInt32($1.1) }
    }
}

extension Duration {
    /// Now, on the clock of the hot key's event times.
    static var eventNow: Duration {
        .seconds(GetCurrentEventTime())
    }
}

import Carbon.HIToolbox
import CappuccinoCore

enum HotkeyEdge {
    case press
    case release
}

/// A Carbon hot key: press and release events, no permission needed. Each instance owns one `id`
/// and leaves the events of other ids to their own handlers. Each edge comes with the time the key
/// event happened, since startup (the clock of `GetCurrentEventTime`).
@MainActor
final class Hotkey {
    private let id: EventHotKeyID
    private let onEdge: (HotkeyEdge, Duration) -> Void
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?

    init(id: UInt32, onEdge: @escaping (HotkeyEdge, Duration) -> Void) {
        self.id = EventHotKeyID(signature: OSType(0x4350_5043), id: id)
        self.onEdge = onEdge
    }

    func register(_ shortcut: Shortcut) -> OSStatus {
        register(keyCode: shortcut.keyCode, modifiers: shortcut.modifiers)
    }

    func register(keyCode: UInt32, modifiers: ShortcutModifiers) -> OSStatus {
        unregister()
        if handler == nil {
            let installed = installHandler()
            guard installed == noErr else { return installed }
        }
        return RegisterEventHotKey(keyCode, modifiers.carbon, id, GetApplicationEventTarget(), 0, &hotKey)
    }

    func unregister() {
        guard let hotKey else { return }
        UnregisterEventHotKey(hotKey)
        self.hotKey = nil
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
                    let hotkey = Unmanaged<Hotkey>.fromOpaque(context).takeUnretainedValue()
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

private extension ShortcutModifiers {
    var carbon: UInt32 {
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

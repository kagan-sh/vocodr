import Carbon.HIToolbox

struct Shortcut {
    let keyCode: UInt32
    let modifiers: UInt32
    let label: String

    static let talk = Shortcut(keyCode: UInt32(kVK_Space), modifiers: UInt32(optionKey), label: "⌥Space")
}

enum HotkeyEdge {
    case press
    case release
}

/// A Carbon hot key: press and release events, no permission needed.
@MainActor
final class Hotkey {
    private let onEdge: (HotkeyEdge) -> Void
    private var handler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?

    init(onEdge: @escaping (HotkeyEdge) -> Void) {
        self.onEdge = onEdge
    }

    func register(_ shortcut: Shortcut) -> OSStatus {
        var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        let installed = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                let edge: HotkeyEdge = GetEventKind(event) == UInt32(kEventHotKeyPressed) ? .press : .release
                MainActor.assumeIsolated {
                    Unmanaged<Hotkey>.fromOpaque(context).takeUnretainedValue().onEdge(edge)
                }
                return noErr
            },
            kinds.count, &kinds, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        guard installed == noErr else { return installed }
        let id = EventHotKeyID(signature: OSType(0x4350_5043), id: 1)
        return RegisterEventHotKey(shortcut.keyCode, shortcut.modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
    }
}

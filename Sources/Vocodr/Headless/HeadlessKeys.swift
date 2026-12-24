#if DEBUG
    import Carbon.HIToolbox
    import Foundation
    import VocodrCore

    @MainActor
    final class HeadlessKeys {
        private let events: HeadlessEvents
        private var bindings: [UInt32: ScriptedHotkey] = [:]
        private var held: Set<String> = []

        init(events: HeadlessEvents) {
            self.events = events
        }

        func make(id: UInt32, onEdge: @escaping (HotkeyEdge, Duration) -> Void) -> ScriptedHotkey {
            let binding = ScriptedHotkey(id: id, onEdge: onEdge)
            bindings[id] = binding
            return binding
        }

        func deliver(_ name: String, phase: String) -> (delivered: Bool, id: UInt32?) {
            guard let (keyCode, modifiers) = Self.request(name) else {
                events.add("key", ["key": name, "phase": phase, "delivered": false])
                return (false, nil)
            }
            switch phase {
            case "press":
                return edge(name, press: true, keyCode: keyCode, modifiers: modifiers)
            case "release":
                guard held.remove(name) != nil else {
                    events.add("key", ["key": name, "phase": phase, "delivered": false])
                    return (false, nil)
                }
                return edge(name, press: false, keyCode: keyCode, modifiers: modifiers)
            case "tap":
                let down = edge(name, press: true, keyCode: keyCode, modifiers: modifiers)
                let up = edge(name, press: false, keyCode: keyCode, modifiers: modifiers)
                return (down.delivered || up.delivered, down.id ?? up.id)
            default:
                return (false, nil)
            }
        }

        private func edge(
            _ name: String, press: Bool, keyCode: UInt32, modifiers: ShortcutModifiers
        ) -> (delivered: Bool, id: UInt32?) {
            guard let binding = bindings.values.first(where: { $0.holds(keyCode: keyCode, modifiers: modifiers) })
            else {
                if !press { held.remove(name) }
                events.add("key", ["key": name, "phase": press ? "press" : "release", "delivered": false])
                return (false, nil)
            }
            if press { held.insert(name) }
            events.add("key", ["key": name, "phase": press ? "press" : "release", "delivered": true, "id": binding.id])
            binding.onEdge(press ? .press : .release, .eventNow)
            return (true, binding.id)
        }

        private static func request(_ name: String) -> (UInt32, ShortcutModifiers)? {
            switch name {
            case "talk": (Shortcut.talk.keyCode, Shortcut.talk.modifiers)
            case "call": (Shortcut.call.keyCode, Shortcut.call.modifiers)
            case "mute": (Shortcut.mute.keyCode, Shortcut.mute.modifiers)
            case "esc": (UInt32(kVK_Escape), [])
            case "tab": (UInt32(kVK_Tab), [])
            case "delete": (UInt32(kVK_Delete), [])
            case "draw": (Shortcut.draw.keyCode, Shortcut.draw.modifiers)
            default: nil
            }
        }
    }

    @MainActor
    final class ScriptedHotkey: HotkeyBinding {
        let id: UInt32
        let onEdge: (HotkeyEdge, Duration) -> Void
        private var registrations: [(keyCode: UInt32, modifiers: ShortcutModifiers)] = []

        init(id: UInt32, onEdge: @escaping (HotkeyEdge, Duration) -> Void) {
            self.id = id
            self.onEdge = onEdge
        }

        func register(keyCode: UInt32, modifiers: Set<ShortcutModifiers>) -> OSStatus {
            unregister()
            registrations = modifiers.map { (keyCode, $0) }
            return noErr
        }

        func unregister() {
            registrations = []
        }

        func holds(keyCode: UInt32, modifiers: ShortcutModifiers) -> Bool {
            registrations.contains { $0.keyCode == keyCode && $0.modifiers == modifiers }
        }
    }
#endif

import AppKit
import Carbon.HIToolbox

/// Names for keys that do not type a character.
enum KeyNames {
    private static let special: [Int: String] = {
        var keys = [
            kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_Delete: "Delete", kVK_Escape: "Esc",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        ]
        let functionKeys = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
            kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20,
        ]
        for (index, code) in functionKeys.enumerated() {
            keys[code] = "F\(index + 1)"
        }
        return keys
    }()

    static func name(for event: NSEvent) -> String? {
        if let name = special[Int(event.keyCode)] { return name }
        guard let characters = event.charactersIgnoringModifiers, characters.count == 1 else { return nil }
        return characters.uppercased()
    }
}

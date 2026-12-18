import AppKit
import Carbon.HIToolbox
import CappuccinoCore
import SwiftUI

/// Names and menu key equivalents for keys that do not type a character.
enum KeyNames {
    private static let special: [Int: (name: String, equivalent: KeyEquivalent)] = {
        var keys: [Int: (name: String, equivalent: KeyEquivalent)] = [
            kVK_Space: ("Space", .space), kVK_Return: ("Return", .return), kVK_Tab: ("Tab", .tab),
            kVK_Delete: ("Delete", .delete), kVK_Escape: ("Esc", .escape),
            kVK_LeftArrow: ("←", .leftArrow), kVK_RightArrow: ("→", .rightArrow),
            kVK_UpArrow: ("↑", .upArrow), kVK_DownArrow: ("↓", .downArrow),
        ]
        let functionKeys = [
            kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12,
        ]
        for (index, code) in functionKeys.enumerated() {
            let scalar = UnicodeScalar(NSF1FunctionKey + index).map(Character.init) ?? " "
            keys[code] = ("F\(index + 1)", KeyEquivalent(scalar))
        }
        return keys
    }()

    static func name(for event: NSEvent) -> String? {
        if let key = special[Int(event.keyCode)] { return key.name }
        guard let characters = event.charactersIgnoringModifiers, characters.count == 1 else { return nil }
        return characters.uppercased()
    }

    static func keyboardShortcut(for shortcut: Shortcut) -> KeyboardShortcut? {
        let typed = shortcut.key.lowercased().first.map { KeyEquivalent($0) }
        guard let equivalent = special[Int(shortcut.keyCode)]?.equivalent ?? typed else { return nil }
        let pairs: [(ShortcutModifiers, SwiftUI.EventModifiers)] = [
            (.control, .control), (.option, .option), (.shift, .shift), (.command, .command),
        ]
        let modifiers = pairs.filter { shortcut.modifiers.contains($0.0) }
            .reduce(into: SwiftUI.EventModifiers()) { $0.insert($1.1) }
        return KeyboardShortcut(equivalent, modifiers: modifiers)
    }
}

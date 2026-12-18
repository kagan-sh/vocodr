import CappuccinoCore
import Foundation
import Testing

struct ShortcutTests {
    @Test func talkIsOptionSpace() {
        #expect(Shortcut.talk.label == "⌥Space")
    }

    @Test(arguments: [ShortcutModifiers(), .shift])
    func refusesAKeyThatStillTypes(_ modifiers: ShortcutModifiers) {
        #expect(throws: ShortcutRefusal.noModifier) {
            try Shortcut(keyCode: 40, key: "K", modifiers: modifiers)
        }
    }

    @Test func labelsModifiersInMacOrder() throws {
        let shortcut = try Shortcut(keyCode: 40, key: "K", modifiers: [.command, .shift, .control, .option])
        #expect(shortcut.label == "⌃⌥⇧⌘K")
    }

    @Test func roundTripsThroughJSON() throws {
        let shortcut = try Shortcut(keyCode: 96, key: "F5", modifiers: .control)
        let data = try JSONEncoder().encode(shortcut)
        #expect(try JSONDecoder().decode(Shortcut.self, from: data) == shortcut)
    }

    @Test func refusesASavedShortcutWithNoModifier() {
        let data = Data(#"{"keyCode":40,"key":"K","modifiers":0}"#.utf8)
        #expect(throws: ShortcutRefusal.noModifier) { try JSONDecoder().decode(Shortcut.self, from: data) }
    }
}

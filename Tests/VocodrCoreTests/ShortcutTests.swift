import Foundation
import Testing
import VocodrCore

struct ShortcutTests {
    @Test(arguments: [ShortcutModifiers(), .shift])
    func refusesAKeyThatStillTypes(_ modifiers: ShortcutModifiers) {
        #expect(throws: ShortcutRefusal.noModifier) {
            try Shortcut(keyCode: 40, key: "K", modifiers: modifiers)
        }
    }

    @Test(arguments: [(UInt32(105), "F13"), (79, "F18"), (90, "F20")])
    func takesAKeyThatTypesNothingAlone(_ keyCode: UInt32, _ key: String) throws {
        let shortcut = try Shortcut(keyCode: keyCode, key: key, modifiers: [])
        #expect(shortcut.label == key)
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

    @Test func aShortcutCannotMatchTheOtherChosenOrFixedKeys() throws {
        #expect(!Shortcut.canBind(.talk, other: .talk))
        #expect(!Shortcut.canBind(.mute, other: .talk))
        #expect(!Shortcut.canBind(.draw, other: .call))
        let custom = try Shortcut(keyCode: 40, key: "K", modifiers: .command)
        #expect(!Shortcut.canBind(custom, other: custom))
        #expect(Shortcut.canBind(custom, other: .talk))
        #expect(Shortcut.fixed.contains { $0.clashes(with: .mute) })
        #expect(Shortcut.fixed.contains { $0.clashes(with: .draw) })
    }

    @Test func shortcutSlotReportsTakenAndClearsOnRebind() throws {
        var state = ShortcutSlotState(Shortcut.call)
        #expect(state.problem == nil)
        state.record(registered: false)
        #expect(state.problem == "\(Shortcut.call.label) is taken by another app. Pick another in Settings.")
        state.record(registered: true)
        #expect(state.problem == nil)
        state.record(registered: false)
        let replacement = try Shortcut(keyCode: 8, key: "C", modifiers: [.option, .shift])
        state.rebind(to: replacement)
        #expect(state.shortcut == replacement)
        #expect(state.problem == nil)
    }
}

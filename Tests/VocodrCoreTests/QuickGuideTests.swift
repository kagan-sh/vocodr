import Testing
import VocodrCore

struct QuickGuideTests {
    @Test func itemsIncludeAllSixNumberedRowsWithLiveShortcuts() {
        let items = QuickGuideItem.items(talkShortcut: "⌥Space", callShortcut: "⌃⌥Space")
        #expect(items.count == 6)
        #expect(items.map(\.number) == ["01", "02", "03", "04", "05", "06"])
        #expect(
            items.map(\.title) == [
                "Talk & Dub",
                "Hands-Free Call Mode",
                "Parallel Agent Chats",
                "Custom Words & Pill",
                "Floating Square",
                "Talk and Draw",
            ])
        #expect(items[0].shortcut == "⌥Space")
        #expect(items[1].shortcut == "⌃⌥Space")
        #expect(items[2].shortcut == nil)
        #expect(items[3].shortcut == nil)
        #expect(items[4].shortcut == nil)
        #expect(items[5].shortcut == "⌥⇧D")
    }

    @Test func itemsReflectUpdatedShortcuts() {
        let items = QuickGuideItem.items(talkShortcut: "F18", callShortcut: "⌘⇧C")
        #expect(items[0].shortcut == "F18")
        #expect(items[1].shortcut == "⌘⇧C")
    }

    @Test func itemsDescribeCoreWorkflows() {
        let items = QuickGuideItem.items(talkShortcut: "⌥Space", callShortcut: "⌃⌥Space")
        #expect(items[0].detail.contains(".m4a"))
        #expect(items[0].detail.contains("Tab"))
        #expect(items[1].detail.contains("barge-in"))
        #expect(items[1].detail.contains("Esc"))
        #expect(items[1].detail.contains(Shortcut.mute.label))
        #expect(items[2].detail.contains("--from"))
        #expect(items[2].detail.contains("--color"))
        #expect(items[2].detail.contains("--voice"))
        #expect(items[3].detail.contains("vocodr dict add"))
        #expect(items[3].detail.contains("Settings > Dictionary"))
        #expect(items[4].detail.contains("Settings > General"))
        #expect(items[4].detail.contains("flies beside the text field"))
        #expect(items[4].detail.contains("small sign"))
        #expect(items[4].detail.contains("hops off screen when idle"))
        #expect(items[5].detail.contains("Settings > General"))
        #expect(items[5].detail.contains("Drag to circle"))
        #expect(items[5].detail.contains("click alone makes no photo"))
        #expect(items[5].detail.contains("⌫ removes the last one"))
        #expect(items[5].detail.contains("Call Mode Esc sends the words and photos"))
    }
}

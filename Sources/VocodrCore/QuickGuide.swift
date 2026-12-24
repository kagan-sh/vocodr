import Foundation

public struct QuickGuideItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let number: String
    public let title: String
    public let shortcut: String?
    public let detail: String

    public init(id: String, number: String, title: String, shortcut: String? = nil, detail: String) {
        self.id = id
        self.number = number
        self.title = title
        self.shortcut = shortcut
        self.detail = detail
    }

    public static func items(talkShortcut: String, callShortcut: String) -> [Self] {
        [
            Self(
                id: "talk-dub",
                number: "01",
                title: "Talk & Dub",
                shortcut: talkShortcut,
                detail: "Hold to talk, tap to toggle. Press Tab while listening to dub an .m4a voice clip."
            ),
            Self(
                id: "call-mode",
                number: "02",
                title: "Hands-Free Call Mode",
                shortcut: callShortcut,
                detail:
                    "Continuous listening with natural pause auto-send and voice barge-in. \(Shortcut.mute.label) mutes the microphone; Esc ends."
            ),
            Self(
                id: "parallel-chats",
                number: "03",
                title: "Parallel Agent Chats",
                detail:
                    "Agents pass --from, --color, and --voice to vocodr say. Single Esc skips one speaker; double Esc clears all."
            ),
            Self(
                id: "dictionary-pill",
                number: "04",
                title: "Custom Words & Pill",
                detail:
                    "Teach spellings with vocodr dict add or Settings > Dictionary. Drag the pill anywhere; double-click to recenter."
            ),
            Self(
                id: "floating-square",
                number: "05",
                title: "Floating Square",
                detail:
                    "Vocodr shows as a floating square or a pill: pick in Settings > General. \(Look.square.sentence)"
            ),
            Self(
                id: "talk-and-draw",
                number: "06",
                title: "Talk and Draw",
                shortcut: Shortcut.draw.label,
                detail:
                    "Turn it on in Settings > General. Drag to circle; a click alone makes no photo. ⌫ removes the last one. In Call Mode Esc sends the words and photos."
            ),
        ]
    }
}

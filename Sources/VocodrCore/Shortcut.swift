public struct ShortcutModifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) {
        self.rawValue = rawValue
    }

    public static let control = ShortcutModifiers(rawValue: 1 << 0)
    public static let option = ShortcutModifiers(rawValue: 1 << 1)
    public static let shift = ShortcutModifiers(rawValue: 1 << 2)
    public static let command = ShortcutModifiers(rawValue: 1 << 3)

    var symbols: String {
        [(Self.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .filter { contains($0.0) }
            .map(\.1)
            .joined()
    }
}

public enum ShortcutRefusal: Error, Equatable {
    case noModifier

    public var message: String {
        switch self {
        case .noModifier: "Add ⌘, ⌥ or ⌃, so the key still types normally, or use a key from F13 to F20."
        }
    }
}

/// A global key combination. `key` is the name shown to the person, such as "Space" or "K".
public struct Shortcut: Codable, Hashable, Sendable {
    public let keyCode: UInt32
    public let key: String
    public let modifiers: ShortcutModifiers

    public static let talk = Shortcut(unchecked: 49, key: "Space", modifiers: .option)
    public static let call = Shortcut(unchecked: 49, key: "Space", modifiers: [.option, .shift])
    public static let mute = Shortcut(unchecked: 46, key: "M", modifiers: [.option, .shift])
    public static let draw = Shortcut(unchecked: 2, key: "D", modifiers: [.option, .shift])
    public static let f13ToF20KeyCodes: Set<UInt32> = [105, 107, 113, 106, 64, 79, 80, 90]

    public init(keyCode: UInt32, key: String, modifiers: ShortcutModifiers) throws(ShortcutRefusal) {
        guard Self.f13ToF20KeyCodes.contains(keyCode) || !modifiers.isDisjoint(with: [.command, .option, .control])
        else { throw .noModifier }
        self.init(unchecked: keyCode, key: key, modifiers: modifiers)
    }

    private init(unchecked keyCode: UInt32, key: String, modifiers: ShortcutModifiers) {
        self.keyCode = keyCode
        self.key = key
        self.modifiers = modifiers
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            keyCode: container.decode(UInt32.self, forKey: .keyCode),
            key: container.decode(String.self, forKey: .key),
            modifiers: container.decode(ShortcutModifiers.self, forKey: .modifiers)
        )
    }

    public var label: String { modifiers.symbols + key }

    public static let fixed: [Shortcut] = [.mute, .draw]

    public func clashes(with other: Shortcut) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    public static func canBind(_ candidate: Shortcut, other: Shortcut) -> Bool {
        !candidate.clashes(with: other) && !fixed.contains { candidate.clashes(with: $0) }
    }
}

public struct ShortcutSlotState: Equatable, Sendable {
    public private(set) var shortcut: Shortcut
    public private(set) var isTaken = false

    public init(_ shortcut: Shortcut) {
        self.shortcut = shortcut
    }

    public var problem: String? {
        isTaken ? "\(shortcut.label) is taken by another app. Pick another in Settings." : nil
    }

    public mutating func record(registered: Bool) {
        isTaken = !registered
    }

    public mutating func rebind(to shortcut: Shortcut) {
        self.shortcut = shortcut
        isTaken = false
    }
}

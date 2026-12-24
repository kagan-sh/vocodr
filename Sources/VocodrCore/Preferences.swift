import Foundation
import Observation

public enum Look: String, CaseIterable, Sendable {
    case pill, square

    public var title: String {
        switch self {
        case .pill: "Pill"
        case .square: "Floating square"
        }
    }

    public var sentence: String {
        switch self {
        case .pill: "A compact capsule that shows what Vocodr is doing."
        case .square:
            "It flies beside the text field, shows its state on its own small sign, and hops off screen when idle."
        }
    }
}

/// The person's settings, saved in `UserDefaults`.
@MainActor
@Observable
public final class Preferences {
    public static let voiceStepChoices = [7, 12, 16]

    private enum Key {
        static let talkShortcut = "talkShortcut"
        static let callShortcut = "callShortcut"
        static let callPause = "callPause"
        static let addsVoiceLine = "addsVoiceLine"
        static let sendsAfterPasting = "sendsAfterPasting"
        static let playsSounds = "playsListenClick"
        static let tapsOnListen = "tapsOnListen"
        static let voiceSteps = "voiceSteps"
        static let hearingModel = "hearingModel"
        static let voiceModel = "voiceModel"
        static let pace = "pace"
        static let dismissedSetup = "dismissedSetup"
        static let dictionary = "customDictionary"
        static let pillPosition = "pillPosition"
        static let look = "look"
        static let squareMood = "squareMood"
        static let squareColor = "squareColor"
        static let squareSize = "squareSize"
        static let squareStaysOnScreen = "squareStaysOnScreen"
        static let squareShowsWords = "squareShowsWords"
        static let squarePosition = "squarePosition"
        static let updaterHasRun = "SUHasLaunchedBefore"
        static let talkAndDraw = "talkAndDraw"
    }

    public var talkShortcut: Shortcut {
        didSet { store.set(try? JSONEncoder().encode(talkShortcut), forKey: Key.talkShortcut) }
    }
    public var callShortcut: Shortcut {
        didSet { store.set(try? JSONEncoder().encode(callShortcut), forKey: Key.callShortcut) }
    }
    public var callPace: CallPace {
        didSet { store.set(callPace.rawValue, forKey: Key.callPause) }
    }
    public var addsVoiceLine: Bool {
        didSet { store.set(addsVoiceLine, forKey: Key.addsVoiceLine) }
    }
    public var sendsAfterPasting: Bool {
        didSet { store.set(sendsAfterPasting, forKey: Key.sendsAfterPasting) }
    }
    public var playsSounds: Bool {
        didSet { store.set(playsSounds, forKey: Key.playsSounds) }
    }
    /// A soft haptic tap on a Force Touch trackpad when listening starts and stops.
    public var tapsOnListen: Bool {
        didSet { store.set(tapsOnListen, forKey: Key.tapsOnListen) }
    }
    public var voiceSteps: Int {
        didSet { store.set(voiceSteps, forKey: Key.voiceSteps) }
    }
    public var pace: Pace {
        didSet { store.set(pace.rawValue, forKey: Key.pace) }
    }

    /// Catalog ids of the picked hearing model and voice.
    public var hearingModel: String {
        didSet { store.set(hearingModel, forKey: Key.hearingModel) }
    }
    public var voiceModel: String {
        didSet { store.set(voiceModel, forKey: Key.voiceModel) }
    }

    public var dismissedSetup: Bool {
        didSet { store.set(dismissedSetup, forKey: Key.dismissedSetup) }
    }
    public var dictionary: CustomDictionary {
        didSet { store.set(try? JSONEncoder().encode(dictionary), forKey: Key.dictionary) }
    }
    public var pillPosition: PillPosition? {
        didSet { save(pillPosition, forKey: Key.pillPosition) }
    }
    public var look: Look {
        didSet { store.set(look.rawValue, forKey: Key.look) }
    }
    public var squareMood: SquareMood {
        didSet { store.set(squareMood.rawValue, forKey: Key.squareMood) }
    }
    public var squareColor: SquareColor {
        didSet { store.set(squareColor.rawValue, forKey: Key.squareColor) }
    }
    public var squareSize: SquareSize {
        didSet { store.set(squareSize.rawValue, forKey: Key.squareSize) }
    }
    public var squareStaysOnScreen: Bool {
        didSet { store.set(squareStaysOnScreen, forKey: Key.squareStaysOnScreen) }
    }
    public var squareShowsWords: Bool {
        didSet { store.set(squareShowsWords, forKey: Key.squareShowsWords) }
    }
    public var squarePosition: PillPosition? {
        didSet { save(squarePosition, forKey: Key.squarePosition) }
    }
    public var talkAndDraw: Bool {
        didSet { store.set(talkAndDraw, forKey: Key.talkAndDraw) }
    }

    @ObservationIgnored private let store: UserDefaults

    public init(store: UserDefaults = .standard) {
        self.store = store
        talkShortcut =
            store.data(forKey: Key.talkShortcut)
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .talk
        callShortcut =
            store.data(forKey: Key.callShortcut)
            .flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .call
        callPace = CallPace(saved: store.object(forKey: Key.callPause))
        addsVoiceLine = store.object(forKey: Key.addsVoiceLine) as? Bool ?? true
        sendsAfterPasting = store.bool(forKey: Key.sendsAfterPasting)
        playsSounds = store.object(forKey: Key.playsSounds) as? Bool ?? true
        tapsOnListen = store.object(forKey: Key.tapsOnListen) as? Bool ?? true
        voiceSteps = store.object(forKey: Key.voiceSteps) as? Int ?? 12
        pace = (store.object(forKey: Key.pace) as? Double).map(Pace.init(nearest:)) ?? .normal
        hearingModel = store.string(forKey: Key.hearingModel) ?? "parakeet-tdt-v3"
        voiceModel = store.string(forKey: Key.voiceModel).flatMap { $0.isEmpty ? nil : $0 } ?? "caramel-2-male"
        dismissedSetup = store.bool(forKey: Key.dismissedSetup)
        dictionary =
            store.data(forKey: Key.dictionary)
            .flatMap { try? JSONDecoder().decode(CustomDictionary.self, from: $0) } ?? CustomDictionary()
        pillPosition = Self.position(in: store, forKey: Key.pillPosition)
        look = store.string(forKey: Key.look).flatMap(Look.init) ?? (Self.isFirstLaunch(store) ? .square : .pill)
        squareMood = store.string(forKey: Key.squareMood).flatMap(SquareMood.init) ?? .lively
        squareColor = store.string(forKey: Key.squareColor).flatMap(SquareColor.init) ?? .ember
        squareSize = store.string(forKey: Key.squareSize).flatMap(SquareSize.init) ?? .regular
        squareStaysOnScreen = store.object(forKey: Key.squareStaysOnScreen) as? Bool ?? false
        squareShowsWords = store.bool(forKey: Key.squareShowsWords)
        squarePosition = Self.position(in: store, forKey: Key.squarePosition)
        talkAndDraw = store.bool(forKey: Key.talkAndDraw)
        store.set(look.rawValue, forKey: Key.look)
    }

    private static func isFirstLaunch(_ store: UserDefaults) -> Bool {
        [Key.dismissedSetup, Key.talkShortcut, Key.hearingModel, Key.voiceModel, Key.pillPosition, Key.updaterHasRun]
            .allSatisfy { store.object(forKey: $0) == nil }
    }

    private func save(_ position: PillPosition?, forKey key: String) {
        if let position {
            store.set(try? JSONEncoder().encode(position), forKey: key)
        } else {
            store.removeObject(forKey: key)
        }
    }

    private static func position(in store: UserDefaults, forKey key: String) -> PillPosition? {
        store.data(forKey: key).flatMap { try? JSONDecoder().decode(PillPosition.self, from: $0) }
    }
}

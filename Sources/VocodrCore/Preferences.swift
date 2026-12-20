import Foundation
import Observation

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
        static let playsListenClick = "playsListenClick"
        static let tapsOnListen = "tapsOnListen"
        static let voiceSteps = "voiceSteps"
        static let hearingModel = "hearingModel"
        static let voiceModel = "voiceModel"
        static let pace = "pace"
        static let setupStep = "setupStep"
        static let dismissedSetup = "dismissedSetup"
        static let dictionary = "customDictionary"
        static let pillPosition = "pillPosition"
    }

    public var talkShortcut: Shortcut {
        didSet { store.set(try? JSONEncoder().encode(talkShortcut), forKey: Key.talkShortcut) }
    }
    public var callShortcut: Shortcut {
        didSet { store.set(try? JSONEncoder().encode(callShortcut), forKey: Key.callShortcut) }
    }
    public var callPause: CallPause {
        didSet { store.set(callPause.rawValue, forKey: Key.callPause) }
    }
    public var addsVoiceLine: Bool {
        didSet { store.set(addsVoiceLine, forKey: Key.addsVoiceLine) }
    }
    public var sendsAfterPasting: Bool {
        didSet { store.set(sendsAfterPasting, forKey: Key.sendsAfterPasting) }
    }
    public var playsListenClick: Bool {
        didSet { store.set(playsListenClick, forKey: Key.playsListenClick) }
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

    public var setupStep: SetupStep {
        didSet { store.set(setupStep.rawValue, forKey: Key.setupStep) }
    }
    public var dismissedSetup: Bool {
        didSet { store.set(dismissedSetup, forKey: Key.dismissedSetup) }
    }
    public var dictionary: CustomDictionary {
        didSet { store.set(try? JSONEncoder().encode(dictionary), forKey: Key.dictionary) }
    }
    public var pillPosition: PillPosition? {
        didSet {
            if let pillPosition {
                store.set(try? JSONEncoder().encode(pillPosition), forKey: Key.pillPosition)
            } else {
                store.removeObject(forKey: Key.pillPosition)
            }
        }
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
        callPause = (store.object(forKey: Key.callPause) as? Double).map(CallPause.init(nearest:)) ?? .normal
        addsVoiceLine = store.object(forKey: Key.addsVoiceLine) as? Bool ?? true
        sendsAfterPasting = store.bool(forKey: Key.sendsAfterPasting)
        playsListenClick = store.object(forKey: Key.playsListenClick) as? Bool ?? true
        tapsOnListen = store.object(forKey: Key.tapsOnListen) as? Bool ?? true
        voiceSteps = store.object(forKey: Key.voiceSteps) as? Int ?? 12
        pace = (store.object(forKey: Key.pace) as? Double).map(Pace.init(nearest:)) ?? .normal
        hearingModel = store.string(forKey: Key.hearingModel) ?? "parakeet-tdt-v3"
        voiceModel = store.string(forKey: Key.voiceModel) ?? "caramel-2-male"
        setupStep = SetupStep(rawValue: store.integer(forKey: Key.setupStep)) ?? .welcome
        dismissedSetup = store.bool(forKey: Key.dismissedSetup)
        dictionary =
            store.data(forKey: Key.dictionary)
            .flatMap { try? JSONDecoder().decode(CustomDictionary.self, from: $0) } ?? CustomDictionary()
        pillPosition =
            store.data(forKey: Key.pillPosition)
            .flatMap { try? JSONDecoder().decode(PillPosition.self, from: $0) }
    }
}

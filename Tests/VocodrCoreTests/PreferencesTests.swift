import Foundation
import Testing
import VocodrCore

@MainActor
struct PreferencesTests {
    let store: UserDefaults

    init() throws {
        let suite = "PreferencesTests-\(UUID().uuidString)"
        store = try #require(UserDefaults(suiteName: suite))
        store.removePersistentDomain(forName: suite)
    }

    @Test func defaults() {
        let preferences = Preferences(store: store)
        #expect(preferences.talkShortcut.label == "⌥Space")
        #expect(preferences.callShortcut.label == "⌥⇧Space")
        #expect(preferences.callPace == .balanced)
        #expect(preferences.addsVoiceLine)
        #expect(!preferences.sendsAfterPasting)
        #expect(preferences.playsSounds)
        #expect(preferences.tapsOnListen)
        #expect(preferences.voiceSteps == 12)
        #expect(preferences.pace == .normal)
        #expect(preferences.hearingModel == "parakeet-tdt-v3")
        #expect(preferences.voiceModel == "caramel-2-male")
        #expect(!preferences.dismissedSetup)
        #expect(preferences.dictionary.entries.isEmpty)
        #expect(preferences.pillPosition == nil)
        #expect(preferences.look == .square)
        #expect(preferences.squareMood == .lively)
        #expect(preferences.squareColor == .ember)
        #expect(preferences.squareSize == .regular)
        #expect(!preferences.squareStaysOnScreen)
        #expect(!preferences.squareShowsWords)
        #expect(preferences.squarePosition == nil)
    }

    @Test func keepsChangesAcrossLaunches() throws {
        let preferences = Preferences(store: store)
        preferences.talkShortcut = try Shortcut(keyCode: 40, key: "K", modifiers: .command)
        preferences.callShortcut = try Shortcut(keyCode: 8, key: "C", modifiers: [.option, .shift])
        preferences.callPace = .patient
        preferences.addsVoiceLine = false
        preferences.sendsAfterPasting = true
        preferences.playsSounds = false
        preferences.tapsOnListen = false
        preferences.voiceSteps = 16
        preferences.pace = .quick
        preferences.hearingModel = "parakeet-tdt-v2"
        preferences.voiceModel = "kokoro-heart"
        preferences.dismissedSetup = true
        var dictionary = CustomDictionary()
        try dictionary.add(aliases: ["vocoder", "vocal"], replacement: "Vocodr")
        preferences.dictionary = dictionary
        preferences.pillPosition = PillPosition(x: 0.25, y: 0.75)
        preferences.look = .square
        preferences.squareMood = .calm
        preferences.squareColor = .jade
        preferences.squareSize = .large
        preferences.squareStaysOnScreen = true
        preferences.squareShowsWords = true
        preferences.squarePosition = PillPosition(x: 1, y: 0.5)
        let again = Preferences(store: store)
        #expect(again.look == .square)
        #expect(again.squareMood == .calm)
        #expect(again.squareColor == .jade)
        #expect(again.squareSize == .large)
        #expect(again.squareStaysOnScreen)
        #expect(again.squareShowsWords)
        #expect(again.squarePosition == PillPosition(x: 1, y: 0.5))
        #expect(again.talkShortcut.label == "⌘K")
        #expect(again.callShortcut.label == "⌥⇧C")
        #expect(again.callPace == .patient)
        #expect(!again.addsVoiceLine)
        #expect(again.sendsAfterPasting)
        #expect(!again.playsSounds)
        #expect(!again.tapsOnListen)
        #expect(again.voiceSteps == 16)
        #expect(again.pace == .quick)
        #expect(again.hearingModel == "parakeet-tdt-v2")
        #expect(again.voiceModel == "kokoro-heart")
        #expect(again.dismissedSetup)
        #expect(again.dictionary == dictionary)
        #expect(again.pillPosition == PillPosition(x: 0.25, y: 0.75))
    }

    @Test func unknownSavedSquareLookFallsBackToDefaults() {
        store.set("charcoal", forKey: "squareColor")
        store.set("huge", forKey: "squareSize")
        let preferences = Preferences(store: store)
        #expect(preferences.squareColor == .ember)
        #expect(preferences.squareSize == .regular)
    }

    @Test func choosingSquareKeepsFinishedSetupDismissed() {
        let preferences = Preferences(store: store)
        preferences.dismissedSetup = true
        preferences.look = .square
        let again = Preferences(store: store)
        #expect(again.look == .square)
        #expect(again.dismissedSetup)
    }

    @Test func aNewPersonKeepsTheSquareAfterSetup() {
        Preferences(store: store).dismissedSetup = true
        #expect(Preferences(store: store).look == .square)
    }

    @Test(arguments: ["dismissedSetup", "voiceModel", "SUHasLaunchedBefore"])
    func someoneWhoUsedVocodrBeforeKeepsThePill(_ key: String) {
        store.set(true, forKey: key)
        #expect(Preferences(store: store).look == .pill)
        #expect(Preferences(store: store).look == .pill)
    }

    @Test func clearsPillPositionWhenReset() {
        let preferences = Preferences(store: store)
        preferences.pillPosition = PillPosition(x: 0.8, y: 0.2)
        #expect(Preferences(store: store).pillPosition == PillPosition(x: 0.8, y: 0.2))
        preferences.pillPosition = nil
        #expect(Preferences(store: store).pillPosition == nil)
    }

    @Test func readsSettingsSavedUnderTheirKeys() {
        store.set(7, forKey: "voiceSteps")
        store.set(false, forKey: "addsVoiceLine")
        store.set("kokoro-heart", forKey: "voiceModel")
        store.set("parakeet-tdt-v2", forKey: "hearingModel")
        let preferences = Preferences(store: store)
        #expect(preferences.voiceSteps == 7)
        #expect(!preferences.addsVoiceLine)
        #expect(preferences.voiceModel == "kokoro-heart")
        #expect(preferences.hearingModel == "parakeet-tdt-v2")
    }

    @Test func anEmptySavedVoiceFallsBackToTheDefault() {
        store.set("", forKey: "voiceModel")
        #expect(Preferences(store: store).voiceModel == "caramel-2-male")
    }

    @Test(arguments: [
        (1.2, CallPace.quick),
        (1.8, .balanced),
        (2.4, .balanced),
        (3.0, .patient),
        (3.5, .patient),
        (0.2, .quick),
        (5.0, .patient),
    ])
    func mapsSavedCallPauseSecondsToThePlainPaceChoice(_ saved: Double, _ expected: CallPace) {
        store.set(saved, forKey: "callPause")
        #expect(Preferences(store: store).callPace == expected)
    }

    @Test func unknownSavedCallPaceFallsBackToBalanced() {
        store.set("future-choice", forKey: "callPause")
        #expect(Preferences(store: store).callPace == .balanced)
    }

    @Test(arguments: [(3.0, Pace.quicker), (0.1, .slower), (0.93, .slow), (1.04, .normal), (1.16, .quicker)])
    func snapsASavedPaceToTheNearestChoice(_ saved: Double, _ pace: Pace) {
        store.set(saved, forKey: "pace")
        #expect(Preferences(store: store).pace == pace)
    }
}

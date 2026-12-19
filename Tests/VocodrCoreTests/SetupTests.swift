import Testing
import VocodrCore

struct SetupTests {
    private static let ready = SetupState(microphone: .allowed, canPaste: true, hasHearing: true, hasVoice: true)

    private static func missing(_ change: (inout SetupState) -> Void) -> SetupState {
        var state = ready
        change(&state)
        return state
    }

    @Test(arguments: [
        missing { $0.microphone = .notAsked }, missing { $0.microphone = .denied }, missing { $0.canPaste = false },
        missing { $0.hasHearing = false },
    ])
    func opensAtLaunchWhileAnEssentialIsMissing(_ state: SetupState) {
        #expect(state.lacksEssentials)
        #expect(state.opensAtLaunch(dismissed: false))
        #expect(!state.opensAtLaunch(dismissed: true))
    }

    @Test func staysClosedWhenOnlyTheVoiceIsMissing() {
        let state = Self.missing { $0.hasVoice = false }
        #expect(!state.lacksEssentials)
        #expect(!state.opensAtLaunch(dismissed: false))
        #expect(!Self.ready.opensAtLaunch(dismissed: false))
    }

    @Test func checkedStepsAreDoneByTheMacPassedStepsByOrder() {
        let fresh = SetupState(microphone: .notAsked, canPaste: false, hasHearing: true, hasVoice: false)
        #expect(!fresh.isDone(.microphone, current: .agents))
        #expect(!fresh.isDone(.paste, current: .agents))
        #expect(!fresh.isDone(.models, current: .agents))
        #expect(Self.ready.isDone(.paste, current: .welcome))
        #expect(fresh.isDone(.welcome, current: .microphone))
        #expect(!fresh.isDone(.talkKey, current: .talkKey))
        #expect(fresh.isDone(.talkKey, current: .tryIt))
    }

    @Test func tryItNamesWhatItStillNeeds() {
        #expect(Self.ready.tryItBlocker == nil)
        #expect(Self.missing { $0.hasVoice = false }.tryItBlocker == nil)
        #expect(Self.missing { $0.microphone = .denied }.tryItBlocker?.contains("microphone") == true)
        #expect(Self.missing { $0.hasHearing = false }.tryItBlocker?.contains("hearing model") == true)
        #expect(Self.missing { $0.canPaste = false }.tryItBlocker?.contains("paste access") == true)
    }

    @Test func stepsRunInOrderAndThreeCheckTheMac() {
        #expect(SetupStep.allCases.map(\.title).first == "Welcome")
        #expect(SetupStep.welcome.previous == nil)
        #expect(SetupStep.agents.next == nil)
        #expect(SetupStep.paste.next == .models)
        #expect(SetupStep.allCases.filter(\.checksTheMac) == [.microphone, .paste, .models])
    }

    @Test(arguments: [
        (26, "Accessibility"), (27, "Device Control and Data Access"), (28, "Device Control and Data Access"),
    ])
    func pastePaneNameMatchesMacOSVersion(majorVersion: Int, expected: String) {
        #expect(SetupState.pastePaneName(macOSMajorVersion: majorVersion) == expected)
    }
}

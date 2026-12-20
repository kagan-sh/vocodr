import Testing
import VocodrCore

struct SetupTests {
    private static let ready = SetupState(
        microphone: .allowed, canPaste: true, hasHearing: true, hasVoice: true, hasCLI: true
    )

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

    @Test func staysClosedWhenOnlyVoiceOrCLIIsMissing() {
        let noVoice = Self.missing { $0.hasVoice = false }
        let noCLI = Self.missing { $0.hasCLI = false }
        #expect(!noVoice.lacksEssentials)
        #expect(!noVoice.opensAtLaunch(dismissed: false))
        #expect(!noCLI.lacksEssentials)
        #expect(!noCLI.opensAtLaunch(dismissed: false))
        #expect(!Self.ready.opensAtLaunch(dismissed: false))
    }

    @Test func tracksFourItemsAndReadyProgressLabel() {
        let partial = SetupState(
            microphone: .allowed, canPaste: true, hasHearing: true, hasVoice: false, hasCLI: false
        )
        #expect(partial.isReady(.microphone))
        #expect(partial.isReady(.paste))
        #expect(!partial.isReady(.models))
        #expect(!partial.isReady(.cli))
        #expect(partial.readyCount == 2)
        #expect(partial.totalCount == 4)
        #expect(!partial.isAllReady)
        #expect(partial.progressLabel == "2 / 4 READY")

        #expect(Self.ready.readyCount == 4)
        #expect(Self.ready.isAllReady)
        #expect(Self.ready.progressLabel == "4 / 4 READY")
    }

    @Test func itemsHaveArchitecturalNumbersAndTitles() {
        #expect(SetupItem.allCases.map(\.number) == ["01", "02", "03", "04"])
        #expect(
            SetupItem.allCases.map(\.title) == [
                "Microphone", "Paste into apps", "Voice & Speech models", "Agent command line",
            ])
    }

    @Test func modelsProgressFormatsPercentAndETA() {
        let withETA = SetupModelsProgress(label: "Caramel-2", fraction: 0.424, timeLeft: .seconds(14))
        #expect(withETA.percent == 42)
        #expect(withETA.detailText.contains("Caramel-2"))
        #expect(withETA.detailText.contains("42%"))
        #expect(withETA.detailText.contains("left"))

        let clamped = SetupModelsProgress(label: "Installing uv", fraction: 1.4, timeLeft: nil)
        #expect(clamped.clampedFraction == 1)
        #expect(clamped.percent == 100)
        #expect(clamped.detailText == "Installing uv · 100%")
    }

    @Test(arguments: [
        (26, "Accessibility"), (27, "Device Control and Data Access"), (28, "Device Control and Data Access"),
    ])
    func pastePaneNameMatchesMacOSVersion(majorVersion: Int, expected: String) {
        #expect(SetupState.pastePaneName(macOSMajorVersion: majorVersion) == expected)
    }
}

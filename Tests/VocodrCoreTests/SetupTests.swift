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

    @Test(arguments: [
        (missing { $0.microphone = .notAsked }, SetupItem.microphone),
        (missing { $0.microphone = .denied }, SetupItem.microphone),
        (missing { $0.canPaste = false }, SetupItem.paste),
        (missing { $0.hasHearing = false }, SetupItem.models),
        (missing { $0.hasVoice = false }, SetupItem.models),
        (missing { $0.hasCLI = false }, SetupItem.cli),
    ])
    func reportsEachMissingItemAsNotReady(state: SetupState, item: SetupItem) {
        #expect(!state.isReady(item))
        #expect(state.readyCount == 3)
        #expect(!state.isAllReady)
        #expect(state.progressLabel == "3 / 4 READY")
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
        #expect(SetupItem.allCases.map(\.number) == ["01", "02", "03", "04", "05"])
        #expect(
            SetupItem.allCases.map(\.title) == [
                "Microphone", "Paste into apps", "Voice & Speech models", "Agent command line", "Talk and draw",
            ])
        #expect(SetupItem.allCases.filter(\.isOptional) == [.talkAndDraw])
    }

    @Test(arguments: [TalkAndDrawSetup.off, .needsScreenRecording, .ready])
    func talkAndDrawIsOptionalAndNeverChangesReadyCount(_ talkAndDraw: TalkAndDrawSetup) {
        let state = Self.missing { $0.talkAndDraw = talkAndDraw }
        #expect(state.readyCount == 4)
        #expect(state.totalCount == 4)
        #expect(state.progressLabel == "4 / 4 READY")
        #expect(state.isAllReady)
        #expect(!state.lacksEssentials)
        #expect(!state.opensAtLaunch(dismissed: false))
        #expect(state.isReady(.talkAndDraw) == (talkAndDraw == .ready))
    }

    @Test func modelsProgressFormatsPercentClampsAndHandlesSubSecondETA() {
        let withETA = SetupModelsProgress(label: "Caramel-2", fraction: 0.424, timeLeft: .seconds(14))
        #expect(withETA.percent == 42)
        #expect(withETA.detailText.contains("Caramel-2"))
        #expect(withETA.detailText.contains("42%"))
        #expect(withETA.detailText.contains("left"))

        let clampedHigh = SetupModelsProgress(label: "Installing uv", fraction: 1.4, timeLeft: nil)
        #expect(clampedHigh.clampedFraction == 1)
        #expect(clampedHigh.percent == 100)
        #expect(clampedHigh.detailText == "Installing uv · 100%")

        let clampedLow = SetupModelsProgress(label: "Parakeet", fraction: -0.2, timeLeft: nil)
        #expect(clampedLow.clampedFraction == 0)
        #expect(clampedLow.percent == 0)
        #expect(clampedLow.detailText == "Parakeet · 0%")

        let subSecond = SetupModelsProgress(label: "Caramel-2", fraction: 0.99, timeLeft: .milliseconds(500))
        #expect(subSecond.detailText == "Caramel-2 · 99%")
        #expect(!subSecond.detailText.contains("left"))
    }

    @Test(arguments: [
        (26, "Accessibility"), (27, "Device Control and Data Access"), (28, "Device Control and Data Access"),
    ])
    func pastePaneNameMatchesMacOSVersion(majorVersion: Int, expected: String) {
        #expect(SetupState.pastePaneName(macOSMajorVersion: majorVersion) == expected)
    }

    @Test func lookChoicesDescribePillAndSquare() {
        #expect(Look.allCases == [.pill, .square])
        #expect(Look.pill.title == "Pill")
        #expect(Look.square.title == "Floating square")
        #expect(Look.pill.sentence == "A compact capsule that shows what Vocodr is doing.")
        #expect(
            Look.square.sentence
                == "It flies beside the text field, shows its state on its own small sign, and hops off screen when idle."
        )
    }
}

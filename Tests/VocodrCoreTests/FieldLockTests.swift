import Testing
import VocodrCore

struct LockNameTests {
    @Test(arguments: [
        ("Kagan", "Message", "Kagan · Message", "Kagan, Message"),
        ("Terminal", "  ", "Terminal", "Terminal"),
        ("Notes", nil, "Notes", "Notes"),
        ("kagan", "Kagan", "kagan", "kagan"),
        (
            "Safari", "A very long browser tab title that stretches the menu",
            "Safari · A very long browser tab title …",
            "Safari, A very long browser tab title that stretches the menu"
        ),
    ])
    func namesTheAppAndPlace(_ app: String, _ place: String?, _ label: String, _ spoken: String) {
        let name = LockName(app: app, place: place, processID: 1)
        #expect(name.label == label)
        #expect(name.spoken == spoken)
        #expect(name.unlockTitle == "Unlock from \(app)")
    }
}

@MainActor
private final class DeliveryLog {
    var steps: [String] = []
    var gone = false
    var goneAfterFocus = false
    var focused = false
    var focusWorks = true

    func run(failing: Bool = false) async throws -> LockedDelivery.Outcome {
        try await LockedDelivery.run(
            isGone: {
                steps.append("isGone")
                return gone
            },
            isFocused: { focused },
            focus: {
                steps.append("focus")
                if goneAfterFocus { gone = true }
                return focusWorks
            },
            deliver: {
                steps.append("deliver")
                if failing { throw CancellationError() }
            },
            handBack: { steps.append("handBack") }
        )
    }
}

struct LockedDeliveryTests {
    @Test @MainActor func sendsStraightInWhileTheLockedFieldHasFocus() async throws {
        let log = DeliveryLog()
        log.focused = true
        #expect(try await log.run() == .delivered)
        #expect(log.steps == ["deliver"])
    }

    @Test @MainActor func movesFocusThereAndHandsItBack() async throws {
        let log = DeliveryLog()
        #expect(try await log.run() == .delivered)
        #expect(log.steps == ["isGone", "focus", "deliver", "handBack"])
    }

    @Test @MainActor func sendsNothingToAGoneField() async throws {
        let log = DeliveryLog()
        log.gone = true
        #expect(try await log.run() == .gone)
        #expect(log.steps == ["isGone"])
    }

    @Test @MainActor func sendsNothingWhenFocusDoesNotArrive() async throws {
        let log = DeliveryLog()
        log.focusWorks = false
        #expect(try await log.run() == .unreachable)
        #expect(log.steps == ["isGone", "focus", "handBack", "isGone"])
    }

    @Test @MainActor func reportsGoneWhenFieldDisappearsDuringFocus() async throws {
        let log = DeliveryLog()
        log.focusWorks = false
        log.goneAfterFocus = true
        #expect(try await log.run() == .gone)
        #expect(log.steps == ["isGone", "focus", "handBack", "isGone"])
    }

    @Test @MainActor func handsFocusBackWhenSendingFails() async {
        let log = DeliveryLog()
        await #expect(throws: CancellationError.self) { try await log.run(failing: true) }
        #expect(log.steps == ["isGone", "focus", "deliver", "handBack"])
    }
}

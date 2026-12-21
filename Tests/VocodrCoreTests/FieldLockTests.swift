import Testing
import VocodrCore

struct LockNameTests {
    @Test(arguments: [
        ("Kagan", "Message", "Kagan · Message", "Kagan, Message"),
        ("Terminal", "  ", "Terminal", "Terminal"),
        ("Notes", nil, "Notes", "Notes"),
        ("kagan", "Kagan", "kagan", "kagan"),
    ])
    func namesTheAppAndPlace(_ app: String, _ place: String?, _ label: String, _ spoken: String) {
        let name = LockName(app: app, place: place)
        #expect(name.label == label)
        #expect(name.spoken == spoken)
    }
}

@MainActor
private final class DeliveryLog {
    var steps: [String] = []
    var gone = false
    var focused = false
    var focusWorks = true

    func run(failing: Bool = false) async throws -> LockedDelivery.Outcome {
        try await LockedDelivery.run(
            isGone: { gone },
            isFocused: { focused },
            focus: {
                steps.append("focus")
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
        #expect(log.steps == ["focus", "deliver", "handBack"])
    }

    @Test @MainActor func sendsNothingToAGoneField() async throws {
        let log = DeliveryLog()
        log.gone = true
        #expect(try await log.run() == .gone)
        #expect(log.steps.isEmpty)
    }

    @Test @MainActor func sendsNothingWhenFocusDoesNotArrive() async throws {
        let log = DeliveryLog()
        log.focusWorks = false
        #expect(try await log.run() == .unreachable)
        #expect(log.steps == ["focus", "handBack"])
    }

    @Test @MainActor func handsFocusBackWhenSendingFails() async {
        let log = DeliveryLog()
        await #expect(throws: CancellationError.self) { try await log.run(failing: true) }
        #expect(log.steps == ["focus", "deliver", "handBack"])
    }
}

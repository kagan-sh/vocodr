import AVFoundation
import Synchronization
import Testing

@testable import Vocodr

/// A microphone that is stuck, fails, or hears a buffer at once.
private final class FakeCapture: MicrophoneCaptureSource {
    enum Behaviour {
        case hears
        case stuck
        case fails
    }

    let device: String?
    let isStopped = Mutex(false)
    private let tap: MicrophoneTap
    private let behaviour: Behaviour

    init(tap: MicrophoneTap, device: String?, behaviour: Behaviour) {
        self.tap = tap
        self.device = device
        self.behaviour = behaviour
    }

    func start() async throws(MicrophoneError) {
        switch behaviour {
        case .hears: tap.deliver(audioBuffer([Float](repeating: 0.5, count: 160), rate: 16_000))
        case .stuck: await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in }
        case .fails: throw .failed("busy")
        }
    }

    func stop() {
        isStopped.withLock { $0 = true }
    }
}

@MainActor
@Suite(.serialized)
struct MicrophoneTests {
    private final class Captures {
        var made: [FakeCapture] = []
        var stopped: [Bool] { made.map { $0.isStopped.withLock { $0 } } }
    }

    private let captures = Captures()

    private func microphone(_ behaviour: @escaping (String?) -> FakeCapture.Behaviour) -> Microphone {
        Microphone.accessOverride = { .allowed }
        Microphone.captureFactory = { [captures] tap, device in
            let capture = FakeCapture(tap: tap, device: device, behaviour: behaviour(device))
            captures.made.append(capture)
            return capture
        }
        return Microphone()
    }

    @Test func aMicrophoneIsOpenOnlyDuringATake() async throws {
        let microphone = microphone { _ in .hears }
        microphone.use("built-in")
        microphone.use("headset")
        #expect(captures.made.isEmpty)

        try await microphone.beginTake()
        #expect(captures.stopped == [false])
        #expect(await microphone.endTake().samples.count == 160)
        #expect(captures.stopped == [true])
    }

    @Test(.timeLimit(.minutes(1)))
    func aStuckMicrophoneDoesNotHoldUpTheOnePickedNext() async throws {
        let microphone = microphone { $0 == "headset" ? .stuck : .hears }
        microphone.use("headset")
        let take = Task { try await microphone.beginTake() }
        while captures.made.isEmpty { await Task.yield() }

        microphone.use("built-in")
        try await take.value
        #expect(captures.made.map(\.device) == ["headset", "built-in"])
        #expect(captures.stopped == [true, false])
    }

    @Test func aTakeAfterAFailedStartOpensTheMicrophoneAgain() async throws {
        let microphone = microphone { $0 == "busy" ? .fails : .hears }
        microphone.use("busy")
        await #expect(throws: MicrophoneError.failed("busy")) { try await microphone.beginTake() }
        #expect(captures.stopped == [true])

        microphone.use("built-in")
        try await microphone.beginTake()
        #expect(captures.stopped == [true, false])
    }
}

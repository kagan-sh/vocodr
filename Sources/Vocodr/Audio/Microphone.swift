import AVFoundation
import Synchronization
import VocodrCore

protocol MicrophoneCaptureSource: AnyObject, Sendable {
    func start() async throws(MicrophoneError)
    func stop()
}

/// The microphone for dictation and for the Sound page's level. One capture serves both: it is made when a take or
/// the level needs it and stopped after, so nothing goes stale in between, the mic light goes out and a headset is
/// not held in call mode.
@MainActor
final class Microphone {
    private enum User {
        case take
        case level
    }

    private static let startLimit: Duration = .seconds(5)
    // Words end after the key is up: keep listening this long after the release.
    private static let tail: Duration = .milliseconds(120)

    /// The take's loudness, for the pill's wave.
    let meter = LevelMeter()
    var onTakeLimit: (@MainActor () -> Void)?
    static let deniedNotice = "Allow Vocodr in Privacy & Security > Microphone, then try again."
    static var accessOverride: (() -> SetupState.Access)?
    static var requestOverride: (() async -> Bool)?
    static var captureFactory: @MainActor (MicrophoneTap, String?) -> any MicrophoneCaptureSource = {
        MicrophoneCapture(tap: $0, device: $1)
    }
    static var access: SetupState.Access {
        if let accessOverride { return accessOverride() }
        return switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }
    private let tap = MicrophoneTap()
    private let levels = LevelWatchers()
    private var capture: (any MicrophoneCaptureSource)?
    private var device: String?
    private var users: Set<User> = []
    private var pendingStart: StartSignal?

    /// Listens to the microphone with this UID from now on, also in the middle of a take.
    func use(_ device: String?) {
        self.device = device
        stopCapture()
        sync()
    }

    func requestAccess() async -> Bool {
        if let requestOverride = Self.requestOverride { return await requestOverride() }
        return await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Opens a take; returns once its first sound has arrived. Throws `.notResponding` when the
    /// microphone has not started within five seconds, and `.closed` when the take ended first.
    func beginTake(capped: Bool = false) async throws(MicrophoneError) {
        meter.reset()
        let signal = StartSignal()
        pendingStart = signal
        tap.open(
            MicrophoneTap.Take(
                heard: { signal.finish(.success(())) },
                levels: { [meter] levels in Task { @MainActor in meter.push(levels) } },
                capped: { [weak self] in Task { @MainActor in self?.onTakeLimit?() } }
            ), capped: capped)
        users.insert(.take)
        sync()
        let limit = Task {
            try await Task.sleep(for: Self.startLimit)
            signal.finish(.failure(.notResponding))
        }
        let result = await signal.wait()
        limit.cancel()
        guard pendingStart === signal else {
            if case .failure(let error) = result { throw error }
            return
        }
        pendingStart = nil
        guard case .failure(let error) = result else { return }
        _ = tap.close()
        users.remove(.take)
        stopCapture()
        sync()
        throw error
    }

    /// Ends the take a moment after the key is up, so the last word is not cut, and returns what it heard.
    func endTake() async -> (samples: [Float], first: Int) {
        if closePendingStart() { return ([], sampleCount) }
        try? await Task.sleep(for: Self.tail)
        let heard = tap.close()
        users.remove(.take)
        sync()
        return heard
    }

    func dropTake() {
        if closePendingStart() { return }
        _ = tap.close()
        users.remove(.take)
        sync()
    }

    private func closePendingStart() -> Bool {
        guard let pending = pendingStart else { return false }
        pendingStart = nil
        _ = tap.close()
        users.remove(.take)
        sync()
        pending.finish(.failure(.closed))
        return true
    }

    /// The last `seconds` heard in this take, at the hearing model's rate.
    func recent(seconds: Int) -> [Float] {
        tap.sink.suffix(seconds: seconds)
    }

    var sampleCount: Int {
        tap.sink.count
    }

    func recent(milliseconds: Int) -> [Float] {
        tap.sink.suffix(milliseconds: milliseconds)
    }

    func samples(from index: Int) -> [Float] {
        tap.sink.samples(from: index)
    }

    func takeSamples(upTo index: Int) -> (samples: [Float], first: Int) {
        tap.sink.takeSamples(upTo: index)
    }

    func drainTake() -> (samples: [Float], first: Int) {
        tap.sink.drain()
    }

    var bufferedSampleCount: Int {
        tap.sink.bufferedCount
    }

    func trimTake(keepingSeconds: Int) {
        tap.sink.trim(keepingMilliseconds: keepingSeconds * 1000)
    }

    @discardableResult
    func watchLevel(_ report: @escaping @MainActor (Float) -> Void) -> Int {
        let wasEmpty = levels.isEmpty
        let id = levels.add(report)
        if wasEmpty {
            tap.watchLevel { [levels] level in
                Task { @MainActor in levels.deliver(level) }
            }
            users.insert(.level)
        }
        sync()
        return id
    }

    func stopWatchingLevel(_ id: Int) {
        guard levels.remove(id), levels.isEmpty else { return }
        tap.watchLevel(nil)
        users.remove(.level)
        sync()
    }

    private func sync() {
        guard !users.isEmpty, Self.access == .allowed else { return stopCapture() }
        guard capture == nil else { return }
        let capture = Self.captureFactory(tap, device)
        self.capture = capture
        Task {
            do throws(MicrophoneError) {
                try await capture.start()
            } catch {
                guard self.capture === capture else { return }
                stopCapture()
                pendingStart?.finish(.failure(error))
            }
        }
    }

    private func stopCapture() {
        capture?.stop()
        capture = nil
    }
}

// The outcome of a take's start, from whichever comes first: the first sound, a failure, the time
// limit or the end of the take.
private final class StartSignal: Sendable {
    private enum State {
        case waiting(CheckedContinuation<Result<Void, MicrophoneError>, Never>?)
        case finished(Result<Void, MicrophoneError>)
    }

    private let state = Mutex(State.waiting(nil))

    func finish(_ result: Result<Void, MicrophoneError>) {
        state.withLock { state in
            guard case .waiting(let waiter) = state else { return }
            state = .finished(result)
            waiter?.resume(returning: result)
        }
    }

    func wait() async -> Result<Void, MicrophoneError> {
        await withCheckedContinuation { waiter in
            state.withLock { state in
                switch state {
                case .waiting: state = .waiting(waiter)
                case .finished(let result): waiter.resume(returning: result)
                }
            }
        }
    }
}

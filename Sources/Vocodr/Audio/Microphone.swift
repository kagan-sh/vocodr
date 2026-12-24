import AVFoundation
import Synchronization
import VocodrCore

protocol MicrophoneCaptureSource: Sendable {
    func want(_ demand: MicrophoneDemand)
    func sync() async throws(MicrophoneError)
    func drop()
}

extension MicrophoneCapture: MicrophoneCaptureSource {}

/// The microphone for dictation and for the Sound page's level. One engine serves both: it runs
/// while a take or the level needs it, and stays built and prepared in between, so the next take
/// starts at once. It is never left running between takes, so the mic light goes out and a
/// headset is not held in call mode.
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
    static var captureFactory: @MainActor (MicrophoneTap, MicrophoneDemand) -> any MicrophoneCaptureSource = {
        MicrophoneCapture(tap: $0.block, demand: $1)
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
    private var capture: any MicrophoneCaptureSource
    private var device: AudioDeviceID?
    private var lifecycle = MicrophoneLifecycle()
    private var users: Set<User> = []
    private var pendingStart: StartSignal?

    init() {
        capture = Self.captureFactory(tap, MicrophoneDemand())
    }

    /// Builds the engine for this microphone now, off the main thread, when the microphone is allowed.
    func use(_ device: AudioDeviceID?) {
        self.device = device
        sync()
    }

    func requestAccess(device: @autoclosure () -> AudioDeviceID?) async -> Bool {
        if let requestOverride = Self.requestOverride {
            let granted = await requestOverride()
            if granted { use(device()) }
            return granted
        }
        let granted = await AVCaptureDevice.requestAccess(for: .audio)
        if granted { use(device()) }
        return granted
    }

    func sleep() {
        lifecycle.sleep()
        sync()
    }

    func wake() {
        lifecycle.wake()
        sync()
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
        sync { signal.finish(.failure($0)) }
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
        if MicrophoneLifecycle.shouldResetCapture(timedOut: error == .notResponding, closedBeforeAudioElapsed: nil) {
            replaceCapture()
        }
        _ = tap.close()
        users.remove(.take)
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
        if MicrophoneLifecycle.shouldResetCapture(
            timedOut: false, closedBeforeAudioElapsed: ContinuousClock.now - pending.started)
        {
            replaceCapture()
        }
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

    private func sync(onFailure: (@Sendable (MicrophoneError) -> Void)? = nil) {
        let allowed = Self.access == .allowed
        let demand = MicrophoneDemand(
            device: device, lifecycle: lifecycle.demand(allowed: allowed, active: !users.isEmpty))
        capture.want(demand)
        let capture = capture
        Task {
            do throws(MicrophoneError) {
                try await capture.sync()
            } catch {
                onFailure?(error)
            }
        }
    }

    // The old capture is stuck in CoreAudio; it lets go of its engine when it returns.
    private func replaceCapture() {
        let old = capture
        old.drop()
        capture = Self.captureFactory(tap, MicrophoneDemand())
        Task { try? await old.sync() }
    }
}

// The outcome of a take's start, from whichever comes first: the first sound, a failure, the time
// limit or the end of the take.
private final class StartSignal: Sendable {
    private enum State {
        case waiting(CheckedContinuation<Result<Void, MicrophoneError>, Never>?)
        case finished(Result<Void, MicrophoneError>)
    }

    let started = ContinuousClock.now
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

import AVFoundation
import OSLog
import Synchronization
import VocodrCore

protocol SpeechOutput: Sendable {
    var meter: LevelMeter { get }
    func warm()
    func play(_ samples: [Float], onPlayed: @escaping @Sendable () -> Void)
    func play(_ cue: Cue) async
    func flush()
    func setHeld(_ held: Bool)
    func route(to device: AudioDeviceID)
    func use(sampleRate: Double)
    func use(pace: Double)
    func close()
}

/// Plays a voice's mono audio at that voice's sample rate, and the cues. The output is
/// started ahead, when a voice is ready or the speaker changes, so a sound only has to be scheduled;
/// it stops after half a minute of silence so the speaker can idle. Starting the output can take most
/// of a second, so the engine lives on its own serial queue: callers only send it commands, which
/// it runs in order. The voice goes through a time-pitch unit, so the pace changes and the pitch stays.
actor SpeechPlayer: SpeechOutput {
    private enum Command {
        case warm
        case play([Float], onPlayed: @Sendable () -> Void)
        case flush
        case hold(Bool)
        case route(AudioDeviceID)
        case sampleRate(Double)
        case pace(Double)
    }

    private static let idleStop: Duration = .seconds(30)

    private let queue = DispatchSerialQueue(label: "sh.kagan.vocodr.speaker")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// What the speaker plays, for the pill's wave.
    nonisolated let meter: LevelMeter
    private nonisolated let commands: AsyncStream<Command>.Continuation
    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let cues = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    // 48 kHz mono float is always a valid format
    // swift-format-ignore: NeverForceUnwrap
    private let cueFormat = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
    private lazy var format = cueFormat
    private var held = false
    private var cueSamples: [Cue: [Float]] = [:]
    private var device: AudioDeviceID?
    private var unplayed = 0
    private var idle: Task<Void, Never>?
    private var observer: (any NSObjectProtocol)?
    private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "voice")

    @MainActor
    init() {
        meter = LevelMeter()
        let (stream, commands) = AsyncStream.makeStream(of: Command.self)
        self.commands = commands
        Task { await self.run(stream) }
    }

    /// Starts the output now, so the next sound only has to be scheduled.
    nonisolated func warm() {
        commands.yield(.warm)
    }

    /// `onPlayed` runs once the samples have played, were dropped, or could not be played.
    nonisolated func play(_ samples: [Float], onPlayed: @escaping @Sendable () -> Void) {
        commands.yield(.play(samples, onPlayed: onPlayed))
    }

    /// Returns once the cue has ended, so a microphone opened next does not hear it as a word.
    func play(_ cue: Cue) async {
        if schedule(cue) { try? await Task.sleep(for: .seconds(cue.duration)) }
    }

    private func schedule(_ cue: Cue) -> Bool {
        guard cue != .reply || !held else { return false }
        let samples = cueSamples[cue] ?? cue.samples(rate: cueFormat.sampleRate)
        cueSamples[cue] = samples
        guard let buffer = Self.buffer(samples, cueFormat), start() else { return false }
        cues.scheduleBuffer(buffer, at: nil, options: .interrupts)
        cues.play()
        if unplayed == 0 { idleSoon() }
        return true
    }

    /// Drops what is scheduled; each dropped buffer still reports that it played.
    nonisolated func flush() {
        commands.yield(.flush)
    }

    /// Holds playback while the microphone records, so the voice is not dictated back.
    nonisolated func setHeld(_ held: Bool) {
        commands.yield(.hold(held))
    }

    /// Moves playback to another speaker. Whatever was scheduled is dropped.
    nonisolated func route(to device: AudioDeviceID) {
        commands.yield(.route(device))
    }

    /// Each voice makes audio at its own rate; whatever was scheduled at the old rate is dropped.
    nonisolated func use(sampleRate: Double) {
        commands.yield(.sampleRate(sampleRate))
    }

    /// Plays the voice faster or slower than it was made, with its pitch kept.
    nonisolated func use(pace: Double) {
        commands.yield(.pace(pace))
    }

    /// Stops the output for good once what is scheduled has been dropped.
    nonisolated func close() {
        commands.yield(.flush)
        commands.finish()
    }

    private func run(_ stream: AsyncStream<Command>) async {
        setUp()
        for await command in stream {
            switch command {
            case .warm: warmUp()
            case .play(let samples, let onPlayed): schedule(samples, onPlayed: onPlayed)
            case .flush: node.stop()
            case .hold(let held): hold(held)
            case .route(let device): moveTo(device)
            case .sampleRate(let rate): change(to: rate)
            case .pace(let rate): pace(rate)
            }
        }
        idle?.cancel()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        engine.stop()
    }

    private func setUp() {
        engine.attach(node)
        engine.attach(timePitch)
        pace(1)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        engine.connect(node, to: timePitch, format: format)
        engine.attach(cues)
        engine.connect(cues, to: engine.mainMixerNode, format: cueFormat)
        cues.volume = 0.4
        tapOutput()
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            Task { await self?.outputChanged() }
        }
    }

    private func warmUp() {
        guard start() else { return }
        if unplayed == 0 { idleSoon() }
    }

    private func schedule(_ samples: [Float], onPlayed: @escaping @Sendable () -> Void) {
        guard !samples.isEmpty,
            let buffer = Self.buffer(samples, format),
            start()
        else { return onPlayed() }
        unplayed += 1
        idle?.cancel()
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            onPlayed()
            Task { await self?.playedOne() }
        }
        if !held, !node.isPlaying { node.play() }
    }

    private func hold(_ held: Bool) {
        self.held = held
        if held {
            node.pause()
        } else if engine.isRunning, unplayed > 0 {
            node.play()
        }
    }

    private func moveTo(_ device: AudioDeviceID) {
        guard device != self.device else { return }
        node.stop()
        engine.stop()
        do {
            try engine.outputNode.auAudioUnit.setDeviceID(device)
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
            tapOutput()
            self.device = device
        } catch {
            logger.error("speaker \(device) refused: \(error)")
        }
        warmUp()
    }

    private func change(to sampleRate: Double) {
        guard sampleRate != format.sampleRate,
            let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)
        else { return }
        node.stop()
        engine.disconnectNodeOutput(node)
        engine.disconnectNodeOutput(timePitch)
        engine.connect(timePitch, to: engine.mainMixerNode, format: format)
        engine.connect(node, to: timePitch, format: format)
        self.format = format
    }

    // At the normal pace the unit is bypassed, so it adds no work or delay.
    private func pace(_ rate: Double) {
        timePitch.rate = Float(rate)
        timePitch.bypass = rate == 1
    }

    private func start() -> Bool {
        guard !engine.isRunning else { return true }
        let started = ContinuousClock.now
        do {
            try engine.start()
            // A player keeps `isPlaying` across an engine stop, yet plays nothing scheduled after it until stopped.
            node.stop()
            cues.stop()
            logger.info("output started in \(ContinuousClock.now - started, privacy: .public)")
            return true
        } catch {
            logger.error("no sound output: \(error.localizedDescription)")
            return false
        }
    }

    // The route or format changed and the engine stopped itself: start again in the new shape.
    private func outputChanged() {
        logger.info("output changed; starting again")
        node.stop()
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
        tapOutput()
        warmUp()
    }

    private func playedOne() {
        unplayed -= 1
        if unplayed == 0 { idleSoon() }
    }

    private func idleSoon() {
        idle?.cancel()
        idle = Task {
            try? await Task.sleep(for: Self.idleStop)
            guard !Task.isCancelled, unplayed == 0 else { return }
            engine.stop()
        }
    }

    private func tapOutput() {
        let mixer = engine.mainMixerNode
        mixer.removeTap(onBus: 0)
        mixer.installTap(
            onBus: 0, bufferSize: 2048, format: nil,
            block: Self.levelTap { [meter] levels in
                Task { @MainActor in meter.push(levels) }
            })
    }

    // The tap runs on an audio thread. The mixer keeps running between lines, so a silence after
    // silence is not reported.
    private nonisolated static func levelTap(_ report: @escaping @Sendable ([Float]) -> Void) -> AVAudioNodeTapBlock {
        let wasSilent = Mutex(false)
        let pace = Mutex(LevelPace())
        return { buffer, _ in
            let levels = Loudness.levels(of: buffer, parts: 2)
            let silent = levels.allSatisfy { $0 == 0 }
            if silent {
                let was = wasSilent.withLock { $0 }
                guard !was else { return }
                wasSilent.withLock { $0 = true }
                report(levels)
                return
            }
            wasSilent.withLock { $0 = false }
            guard pace.withLock({ $0.admit(at: .now) }) else { return }
            report(levels)
        }
    }

    private static func buffer(_ samples: [Float], _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = buffer.floatChannelData?[0]
        else { return nil }
        buffer.frameLength = buffer.frameCapacity
        channel.update(from: samples, count: samples.count)
        return buffer
    }
}

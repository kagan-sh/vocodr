import AVFoundation
import OSLog
import Synchronization
import VocodrCore

enum MicrophoneError: Error, Equatable {
    case noMicrophone
    case notResponding
    case closed
    case failed(String)

    var message: String {
        switch self {
        case .noMicrophone: "No microphone is connected."
        case .notResponding: "The microphone is not responding."
        case .closed: ""
        case .failed(let reason): "The microphone did not start: \(reason)"
        }
    }
}

/// What the microphone should do; the main actor sets it and the capture makes it so.
struct MicrophoneDemand: Equatable, Sendable {
    var device: AudioDeviceID?
    var lifecycle = MicrophoneLifecycle.Demand(prepared: false, running: false, generation: 0)
}

/// The one input engine, kept prepared, so a take is only a start and a stop. It has its own serial queue, because
/// CoreAudio can block for seconds. Its tap is installed once and stays. An engine is never freed: AVFAudio may
/// still have a device change queued for it, which would then read freed memory.
actor MicrophoneCapture {
    static let bufferSize: AVAudioFrameCount = 1024

    private let queue = DispatchSerialQueue(label: "sh.kagan.vocodr.microphone")
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let tap: AVAudioNodeTapBlock
    private let demand: Mutex<MicrophoneDemand>
    private let isDropped = Atomic(false)
    private var engine: AVAudioEngine?
    private var device: AudioDeviceID?
    private var generation: UInt64 = 0
    private var observer: (any NSObjectProtocol)?
    private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "microphone")

    init(tap: @escaping AVAudioNodeTapBlock, demand: MicrophoneDemand) {
        self.tap = tap
        self.demand = Mutex(demand)
    }

    nonisolated func want(_ demand: MicrophoneDemand) {
        self.demand.withLock { $0 = demand }
    }

    /// Gives up on this capture, which is stuck in CoreAudio: it tears itself down when it returns.
    nonisolated func drop() {
        isDropped.store(true, ordering: .relaxed)
    }

    /// Makes the engine match the latest demand. Calls may come in any order; each one converges.
    func sync() throws(MicrophoneError) {
        defer { if isDropped.load(ordering: .relaxed) { tearDown() } }
        let wanted = demand.withLock { $0 }
        guard !isDropped.load(ordering: .relaxed), wanted.lifecycle.prepared || wanted.lifecycle.running else {
            return tearDown()
        }
        if engine == nil || wanted.device != device || wanted.lifecycle.generation != generation {
            tearDown()
            try build(for: wanted.device, generation: wanted.lifecycle.generation)
        }
        guard let engine, wanted.lifecycle.running != engine.isRunning else { return }
        if wanted.lifecycle.running {
            do {
                try engine.start()
            } catch {
                logger.error("start failed, building again: \(error.localizedDescription, privacy: .public)")
                tearDown()
                try build(for: wanted.device, generation: wanted.lifecycle.generation)
                do {
                    try self.engine?.start()
                } catch {
                    throw .failed(error.localizedDescription)
                }
            }
        } else {
            engine.stop()
        }
    }

    private func build(for device: AudioDeviceID?, generation: UInt64) throws(MicrophoneError) {
        let started = ContinuousClock.now
        defer { logger.info("built for device \(device ?? 0) in \(ContinuousClock.now - started, privacy: .public)") }
        let engine = Unmanaged.passRetained(AVAudioEngine()).takeUnretainedValue()
        let input = engine.inputNode
        if let device {
            do {
                try input.auAudioUnit.setDeviceID(device)
            } catch {
                throw .failed(error.localizedDescription)
            }
        }
        // Without this, start() quietly goes back to the default microphone (macOS 27).
        engine.prepare()
        self.engine = engine
        self.device = device
        self.generation = generation
        try installTap()
        let engineID = ObjectIdentifier(engine)
        observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            Task { await self?.configurationChanged(for: engineID) }
        }
    }

    private func installTap() throws(MicrophoneError) {
        guard let input = engine?.inputNode else { return }
        let format = input.inputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            tearDown()
            throw .noMicrophone
        }
        input.removeTap(onBus: 0)
        // A headset switching profile can change the rate since the read above: the old call then aborts the app.
        guard #available(macOS 27, *) else {
            return input.installTap(onBus: 0, bufferSize: Self.bufferSize, format: format, block: tap)
        }
        do {
            try input.__installTap(onBus: 0, bufferSize: Self.bufferSize, format: format, error: (), block: tap)
        } catch {
            tearDown()
            throw .failed(error.localizedDescription)
        }
    }

    // Rebuilding when the device did not move loops forever on macOS because setDeviceID emits another change.
    private func configurationChanged(for engineID: ObjectIdentifier) {
        guard let engine, ObjectIdentifier(engine) == engineID else { return }
        let moved = device.map { engine.inputNode.auAudioUnit.deviceID != $0 } ?? false
        logger.info("configuration changed, microphone moved: \(moved, privacy: .public)")
        if moved {
            tearDown()
        } else {
            engine.stop()
            try? installTap()
            engine.prepare()
        }
        try? sync()
    }

    private func tearDown() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        device = nil
    }
}

import AVFoundation
import AppKit
import OSLog
import Observation
import VocodrCore

@MainActor
@Observable
final class CallModeController {
    private static let pollInterval: Duration = .milliseconds(120)
    private static let vadWindowMilliseconds = 400

    private(set) var phase: CallPhase?
    var isActive: Bool { phase != nil }

    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let devices: AudioDevices
    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private let paster = Paster()
    @ObservationIgnored private var hotkey: Hotkey?
    @ObservationIgnored private var detector = CallTurnDetector()
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "call")

    init(
        dictation: Dictation,
        voice: Voice,
        preferences: Preferences,
        devices: AudioDevices,
        microphone: Microphone
    ) {
        self.dictation = dictation
        self.voice = voice
        self.preferences = preferences
        self.devices = devices
        self.microphone = microphone
    }

    func startHotkey() {
        let hotkey = Hotkey(id: 4) { [weak self] edge, _ in
            guard edge == .press else { return }
            self?.toggle()
        }
        if hotkey.register(preferences.callShortcut) != noErr {
            logger.notice("Call Mode shortcut \(self.preferences.callShortcut.label, privacy: .public) is taken")
        }
        self.hotkey = hotkey
    }

    func rebind(to shortcut: Shortcut) -> Bool {
        guard shortcut != preferences.talkShortcut, let hotkey else { return false }
        guard hotkey.register(shortcut) == noErr else {
            _ = hotkey.register(preferences.callShortcut)
            return false
        }
        preferences.callShortcut = shortcut
        return true
    }

    func pauseHotkey() {
        hotkey?.unregister()
    }

    func resumeHotkey() {
        _ = hotkey?.register(preferences.callShortcut)
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func start() {
        guard !isActive else { return }
        guard let transcriber = dictation.loadedTranscriber else {
            return dictation.showNotice(Status.loading.text)
        }
        do {
            try paster.checkReady()
        } catch {
            return dictation.showNotice(error.message)
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            break
        case .notDetermined:
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .audio)
                if granted { microphone.use(devices.microphones.current?.id) }
                dictation.showNotice(
                    granted
                        ? "Microphone allowed. Press \(preferences.callShortcut.label) to start Call Mode."
                        : "Allow Vocodr in Privacy & Security > Microphone, then try again."
                )
            }
            return
        default:
            return dictation.showNotice("Allow Vocodr in Privacy & Security > Microphone, then try again.")
        }

        _ = dictation.cancelTake()
        dictation.cancelSend()
        if preferences.playsListenClick { voice.playClick() }
        if preferences.tapsOnListen {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        detector.reset()
        phase = .listening
        loopTask = Task { await runLoop(with: transcriber) }
    }

    func stop() {
        guard isActive || loopTask != nil else { return }
        loopTask?.cancel()
        loopTask = nil
        detector.reset()
        microphone.dropTake()
        voice.stop()
        phase = nil
        if preferences.tapsOnListen {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    private func runLoop(with transcriber: Transcriber) async {
        do throws(MicrophoneError) {
            try await microphone.beginTake()
        } catch {
            if isActive, error != .closed {
                dictation.showNotice(error.message)
            }
            stop()
            return
        }

        let origin = ContinuousClock.now
        while !Task.isCancelled && isActive {
            try? await Task.sleep(for: Self.pollInterval)
            guard !Task.isCancelled && isActive else { break }

            let window = microphone.recent(milliseconds: Self.vadWindowMilliseconds)
            let hasSpeech = await transcriber.hasSpeech(in: window)
            guard !Task.isCancelled && isActive else { break }

            let agentSpeaking = voice.isSpeaking
            let elapsed = ContinuousClock.now - origin
            let event = detector.step(
                hasSpeech: hasSpeech,
                isAgentSpeaking: agentSpeaking,
                at: elapsed,
                pause: preferences.callPause.duration
            )

            switch event {
            case .bargeIn:
                voice.stop()
                phase = .capturing
            case .speechStarted:
                phase = .capturing
            case .commitTurn:
                await commitTurn(with: transcriber)
            case nil:
                if !detector.isCapturing {
                    microphone.trimTake(keepingSeconds: 1)
                    let next: CallPhase = agentSpeaking ? .speaking : .listening
                    if phase != next { phase = next }
                }
            }
        }
    }

    private func commitTurn(with transcriber: Transcriber) async {
        let samples = microphone.drainTake()
        guard !samples.isEmpty else {
            phase = voice.isSpeaking ? .speaking : .listening
            return
        }
        phase = .thinking
        let dictionary = preferences.dictionary
        do {
            let raw = try await transcriber.transcribe(samples)
            let corrected = dictionary.apply(to: raw)
            if let text = PasteText.compose(corrected, addingVoiceLine: true) {
                try await paster.paste(text)
                try paster.pressReturn()
            }
        } catch let refusal as PasteRefusal {
            dictation.showNotice(refusal.message)
        } catch {
            dictation.showNotice("Call Mode failed: \(error.localizedDescription)")
        }
        if isActive {
            phase = voice.isSpeaking ? .speaking : .listening
        }
    }
}

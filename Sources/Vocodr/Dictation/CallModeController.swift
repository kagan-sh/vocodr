import AVFoundation
import AppKit
import Carbon.HIToolbox
import Observation
import VocodrCore

@MainActor
@Observable
final class CallModeController {
    private static let pollInterval: Duration = .milliseconds(200)
    private static let vadWindowMilliseconds = 1000
    private static let postPasteDelay: Duration = .milliseconds(80)
    private static let bargeInMinLevel: Float = 0.65
    private static let bargeInSpeakerRatio: Float = 1.6

    private(set) var phase: CallPhase?
    var isActive: Bool { phase != nil }

    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let devices: AudioDevices
    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private let paster: Paster
    @ObservationIgnored private var slot: ShortcutSlot?
    @ObservationIgnored private var detector = CallTurnDetector()
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var sessionID = 0
    @ObservationIgnored private var securePause = CallSecurePause()

    init(
        dictation: Dictation,
        voice: Voice,
        preferences: Preferences,
        devices: AudioDevices,
        microphone: Microphone,
        paster: Paster
    ) {
        self.dictation = dictation
        self.voice = voice
        self.preferences = preferences
        self.devices = devices
        self.microphone = microphone
        self.paster = paster
    }

    func startHotkey() {
        let slot = ShortcutSlot(
            id: 4, preferences: preferences, shortcut: \.callShortcut, other: \.talkShortcut
        ) { [weak self] edge, _ in
            guard edge == .press else { return }
            self?.toggle()
        }
        slot.register()
        if let problem = slot.problem { dictation.showNotice(problem) }
        self.slot = slot
    }

    func rebind(to shortcut: Shortcut) -> Bool {
        slot?.rebind(to: shortcut) ?? false
    }

    func pauseHotkey() {
        slot?.unregister()
    }

    func resumeHotkey() {
        slot?.register()
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func start() {
        guard !isActive else { return }
        guard !dictation.isTranscribing else { return dictation.showNotice(Dictation.stillTranscribing) }
        guard let transcriber = dictation.loadedTranscriber else {
            return dictation.showNotice(dictation.notLoadedReason)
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
        securePause = CallSecurePause()
        sessionID += 1
        let session = sessionID
        phase = .listening
        loopTask = Task { await runLoop(session: session, with: transcriber) }
    }

    func stop() {
        guard isActive || loopTask != nil else { return }
        sessionID += 1
        loopTask?.cancel()
        loopTask = nil
        securePause = CallSecurePause()
        detector.reset()
        voice.hold(false)
        microphone.dropTake()
        voice.stop()
        phase = nil
        if preferences.tapsOnListen {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    private func runLoop(session: Int, with transcriber: Transcriber) async {
        do throws(MicrophoneError) {
            try await microphone.beginTake()
        } catch {
            guard session == sessionID, !Task.isCancelled else { return }
            if isActive, error != .closed {
                dictation.showNotice(error.message)
            }
            stop()
            return
        }

        let origin = ContinuousClock.now
        while !Task.isCancelled, session == sessionID, isActive {
            try? await Task.sleep(for: Self.pollInterval)
            guard !Task.isCancelled, session == sessionID, isActive else { break }

            let secureInput = IsSecureEventInputEnabled()
            if securePause.update(secureInput: secureInput) {
                dictation.showNotice(PasteRefusal.secureInput.message)
            }
            if secureInput {
                detector.reset()
                voice.hold(false)
                _ = microphone.drainTake()
                let next: CallPhase = voice.isSpeaking ? .speaking : .listening
                if phase != next { phase = next }
                continue
            }

            let window = microphone.recent(milliseconds: Self.vadWindowMilliseconds)
            let rawSpeech =
                CallAudio.hasSignal(window)
                ? await transcriber.hasRecentSpeech(in: window) : false
            guard !Task.isCancelled, session == sessionID, isActive else { break }

            let agentSpeaking = voice.isSpeaking
            let peakLevel = microphone.meter.levels.last ?? 0
            let speakerLevel = voice.meter.levels.last ?? 0
            let bargeInThreshold = max(Self.bargeInMinLevel, speakerLevel * Self.bargeInSpeakerRatio)
            let hasSpeech =
                agentSpeaking && !detector.isCapturing
                ? (rawSpeech && peakLevel >= bargeInThreshold)
                : rawSpeech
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
                voice.hold(true)
                _ = microphone.drainTake()
                phase = .capturing
            case .speechStarted:
                voice.hold(true)
                phase = .capturing
            case .commitTurn:
                voice.hold(false)
                await commitTurn(session: session, with: transcriber)
            case nil:
                if !detector.isCapturing {
                    if agentSpeaking || detector.isInEchoCooldown(at: elapsed) {
                        _ = microphone.drainTake()
                    } else {
                        microphone.trimTake(keepingSeconds: 1)
                    }
                    let next: CallPhase = agentSpeaking ? .speaking : .listening
                    if phase != next { phase = next }
                }
            }
        }
    }

    private func commitTurn(session: Int, with transcriber: Transcriber) async {
        let samples = microphone.drainTake()
        guard !samples.isEmpty else {
            if session == sessionID, isActive { phase = voice.isSpeaking ? .speaking : .listening }
            return
        }
        phase = .thinking
        let dictionary = preferences.dictionary
        var composed: String?
        do {
            let raw = try await transcriber.transcribe(samples)
            guard session == sessionID, !Task.isCancelled, isActive else { return }
            let corrected = dictionary.apply(to: raw)
            if let text = PasteText.compose(corrected, addingVoiceLine: true) {
                composed = text
                try await paster.paste(text)
                composed = nil
                try await Task.sleep(for: Self.postPasteDelay)
                guard session == sessionID, !Task.isCancelled, isActive else { return }
                do {
                    try paster.pressReturn()
                } catch {
                    _ = securePause.update(secureInput: true)
                    dictation.showNotice(Dictation.notSent)
                }
            }
        } catch is CancellationError {
            return
        } catch let refusal as PasteRefusal {
            guard session == sessionID, !Task.isCancelled else { return }
            if refusal == .secureInput { _ = securePause.update(secureInput: true) }
            if let composed {
                dictation.kept = .text(composed)
                dictation.showNotice("\(refusal.message) \(Dictation.keptNotice)")
            } else {
                dictation.showNotice(refusal.message)
            }
            if refusal == .noAccessibility {
                stop()
                return
            }
        } catch {
            guard session == sessionID, !Task.isCancelled else { return }
            dictation.showNotice("Call Mode failed: \(error.localizedDescription)")
        }
        if session == sessionID, !Task.isCancelled, isActive {
            phase = voice.isSpeaking ? .speaking : .listening
        }
    }
}

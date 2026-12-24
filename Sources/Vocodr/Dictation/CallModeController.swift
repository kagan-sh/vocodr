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
    private(set) var lock: LockName?
    private var line = CallMicrophone()
    var isActive: Bool { phase != nil }
    var isMuted: Bool { line.isMuted }
    var isListening: Bool { isActive && !isMuted }
    private var restingPhase: CallPhase { isMuted ? .muted : voice.isSpeaking ? .speaking : .listening }

    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let devices: AudioDevices
    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private let paster: Paster
    @ObservationIgnored private let probe: CallTurnProbe
    @ObservationIgnored private var slot: ShortcutSlot?
    @ObservationIgnored private var detector = CallTurnDetector()
    @ObservationIgnored private var loopTask: Task<Void, Never>?
    @ObservationIgnored private var sessionID = 0
    @ObservationIgnored private var securePause = CallSecurePause()
    @ObservationIgnored private var lockedField: FocusedField?
    @ObservationIgnored private var lockedThread: Task<KaganThread?, Never>?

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
        probe = CallTurnProbe(microphone: microphone)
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
        switch Microphone.access {
        case .allowed:
            break
        case .notAsked:
            Task {
                let granted = await microphone.requestAccess(device: devices.microphones.current?.id)
                dictation.showNotice(
                    granted
                        ? "Microphone allowed. Press \(preferences.callShortcut.label) to start Call Mode."
                        : Microphone.deniedNotice
                )
            }
            return
        case .denied:
            return dictation.showNotice(Microphone.deniedNotice)
        }

        _ = dictation.cancelTake()
        dictation.cancelSend()
        let cue = voice.play(.call)
        if preferences.tapsOnListen {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        detector.reset()
        probe.reset()
        securePause = CallSecurePause()
        sessionID += 1
        let session = sessionID
        lock(to: FocusedField.current())
        phase = .listening
        loopTask = Task {
            await cue?.value
            await runLoop(session: session, with: transcriber)
        }
    }

    func stop() {
        guard isActive || loopTask != nil else { return }
        sessionID += 1
        loopTask?.cancel()
        loopTask = nil
        securePause = CallSecurePause()
        detector.reset()
        probe.reset()
        voice.hold(false)
        microphone.dropTake()
        voice.stop()
        lock(to: nil)
        line = CallMicrophone()
        phase = nil
        if preferences.tapsOnListen {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
    }

    func toggleMute() {
        guard isActive else { return }
        line.toggleMute()
        if isMuted {
            detector.reset()
            probe.reset()
            voice.hold(false)
            microphone.dropTake()
        }
        phase = restingPhase
    }

    func toggleLock() {
        guard isActive else { return }
        if lockedField != nil { return lock(to: nil) }
        guard let field = FocusedField.current() else { return dictation.showNotice(Self.nothingToLock) }
        lock(to: field)
    }

    private func lock(to field: FocusedField?) {
        lockedField = field
        lockedThread = field.map { field in
            let title = field.windowTitle
            return Task { await KaganThread.find(in: field.app, windowTitle: title) }
        }
        lock = field?.name
    }

    private func openMicrophone(session: Int) async -> Bool {
        do throws(MicrophoneError) {
            try await microphone.beginTake()
            return true
        } catch {
            guard session == sessionID, !Task.isCancelled else { return false }
            guard line.isOpen else { return true }
            if isActive, error != .closed {
                dictation.showNotice(error.message)
            }
            stop()
            return false
        }
    }

    private func runLoop(session: Int, with transcriber: Transcriber) async {
        let origin = ContinuousClock.now
        while !Task.isCancelled, session == sessionID, isActive {
            if line.claimOpening() {
                guard await openMicrophone(session: session) else { return }
            }
            try? await Task.sleep(for: Self.pollInterval)
            guard !Task.isCancelled, session == sessionID, isActive else { break }
            guard line.isOpen else { continue }

            let secureInput = IsSecureEventInputEnabled()
            if securePause.update(secureInput: secureInput) {
                dictation.showNotice(PasteRefusal.secureInput.message)
            }
            if secureInput {
                detector.reset()
                probe.reset()
                voice.hold(false)
                _ = microphone.drainTake()
                if phase != restingPhase { phase = restingPhase }
                continue
            }

            let window = microphone.recent(milliseconds: Self.vadWindowMilliseconds)
            let rawSpeech =
                CallAudio.hasSignal(window)
                ? await transcriber.hasRecentSpeech(in: window) : false
            guard !Task.isCancelled, session == sessionID, isActive else { break }
            guard line.isOpen else { continue }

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
                pace: preferences.callPace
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
            case .probe:
                probe.start(with: transcriber, dictionary: preferences.dictionary) { [weak self] in
                    self?.detector.judge($0)
                }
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
                    if phase != restingPhase { phase = restingPhase }
                }
            }
        }
    }

    private func commitTurn(session: Int, with transcriber: Transcriber) async {
        let (heard, samples) = probe.takeTurn()
        guard !samples.isEmpty else {
            if session == sessionID, isActive { phase = restingPhase }
            return
        }
        phase = .thinking
        let dictionary = preferences.dictionary
        var composed: String?
        do {
            var corrected = heard ?? ""
            if heard == nil { corrected = try await transcriber.transcribe(samples, dictionary: dictionary) }
            guard session == sessionID, !Task.isCancelled, isActive else { return }
            if let text = PasteText.compose(corrected, addingVoiceLine: true) {
                composed = text
                try await send(text, session: session)
            }
        } catch is CancellationError {
            return
        } catch let refusal as PasteRefusal {
            guard session == sessionID, !Task.isCancelled else { return }
            if refusal == .secureInput { _ = securePause.update(secureInput: true) }
            if let composed {
                dictation.kept.add(.text(composed))
                dictation.showNotice("\(refusal.message) \(Dictation.keptNotice)")
            } else {
                dictation.showNotice(refusal.message)
            }
            if refusal == .lockGone { lock(to: nil) }
            if refusal == .noAccessibility {
                stop()
                return
            }
        } catch {
            guard session == sessionID, !Task.isCancelled else { return }
            dictation.showNotice("Call Mode failed: \(error.localizedDescription)")
        }
        if session == sessionID, !Task.isCancelled, isActive {
            phase = restingPhase
        }
    }

    private func send(_ text: String, session: Int) async throws {
        var posted = false
        let deliver = {
            guard session == self.sessionID, !Task.isCancelled, self.isActive else { return }
            try await self.paster.paste(text)
            posted = true
            try await Task.sleep(for: Self.postPasteDelay)
            guard session == self.sessionID, !Task.isCancelled, self.isActive else { return }
            do {
                try self.paster.pressReturn()
            } catch {
                _ = self.securePause.update(secureInput: true)
                self.dictation.showNotice(Dictation.notSent)
            }
        }
        guard let field = lockedField else { return try await deliver() }
        if let thread = await lockedThread?.value { return try await thread.send(text) }
        var previous: FocusedField?
        let outcome = try await LockedDelivery.run(
            isGone: { await field.isGone() }, isFocused: { await field.isFocused() },
            focus: {
                previous = FocusedField.current()
                if previous?.app == field.app { await previous?.findTab() }
                return await field.focus()
            },
            deliver: deliver, handBack: { await field.handBack(to: previous, waitForKeys: posted) })
        switch outcome {
        case .delivered: break
        case .gone: throw PasteRefusal.lockGone
        case .unreachable: throw PasteRefusal.lockUnreachable
        }
    }

    private static let nothingToLock = "No field to lock to. Click into one first."
}

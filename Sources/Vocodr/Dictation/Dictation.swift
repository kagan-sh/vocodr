import AVFoundation
import AppKit
import OSLog
import Observation
import VocodrCore

@MainActor
@Observable
final class Dictation {
    /// Where the words of a take go: into the front app, or only into the log while takes are rehearsed.
    enum Delivery {
        case paste
        case log
    }

    private(set) var status = Status.loading {
        didSet {
            voice.hold(status.isListening)
            if status.isListening != oldValue.isListening, preferences.tapsOnListen {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }

    /// The words heard so far in this take.
    let transcript = LiveTranscript()
    private(set) var outputMode = OutputMode.text
    /// When the key of the current take went down, on the hot key's clock.
    @ObservationIgnored private(set) var pressedAt = Duration.zero

    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let devices: AudioDevices
    @ObservationIgnored private let library: ModelLibrary
    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private let delivery: Delivery

    @ObservationIgnored private var transcriber: Transcriber?
    var loadedTranscriber: Transcriber? { transcriber }
    var isTranscribing: Bool { transcription != nil }
    @ObservationIgnored var onWillBeginTake: (() -> Void)?
    /// The hearing model loaded or loading now.
    private(set) var hearing: CatalogEntry?
    var kept: KeptTake?
    @ObservationIgnored private var gesture = HotkeyGesture()
    @ObservationIgnored private let paster: Paster
    @ObservationIgnored private var slot: ShortcutSlot?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var coveredFailure: String?
    // The last take, from its release until its words are pasted.
    @ObservationIgnored private var transcription: Task<Void, Never>?
    @ObservationIgnored private var sending: Task<Void, Never>?

    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "dictation")

    init(
        voice: Voice, preferences: Preferences, devices: AudioDevices, library: ModelLibrary, microphone: Microphone,
        paster: Paster, delivery: Delivery = .paste
    ) {
        self.voice = voice
        self.preferences = preferences
        self.devices = devices
        self.library = library
        self.microphone = microphone
        self.paster = paster
        self.delivery = delivery
    }

    /// The take's loudness, for the pill's wave.
    var meter: LevelMeter {
        microphone.meter
    }

    func start() {
        let slot = ShortcutSlot(
            id: 1, preferences: preferences, shortcut: \.talkShortcut, other: \.callShortcut
        ) { [weak self] edge, time in self?.handle(edge, at: time) }
        slot.register()
        if let problem = slot.problem { status = .failed(problem) }
        self.slot = slot
        microphone.onTakeLimit = { [weak self] in
            guard let self, status.isListening else { return }
            logger.info("take: reached its length limit")
            gesture.cancel()
            finishRecording()
        }
    }

    func use(_ id: String) {
        preferences.hearingModel = id
        refresh()
    }

    /// Loads the picked hearing model, or another downloaded one while the pick is not on disk.
    /// The old model keeps working until the new one has loaded.
    func refresh() {
        let catalog = library.catalog
        let ready = catalog.entries(of: .hearing).filter(library.isReady)
        guard let pick = ready.first(where: { $0.id == preferences.hearingModel }) ?? ready.first,
            let vad = pick.requires.compactMap(catalog.entry).first
        else {
            if library.shelf.downloading.isEmpty, transcriber == nil {
                status = .failed(Self.noHearing)
            }
            return
        }
        guard pick != hearing else { return }
        hearing = pick
        coveredFailure = nil
        if status == .failed(Self.noHearing) { status = .loading }
        Task {
            do {
                let started = ContinuousClock.now
                let loaded = try await Transcriber.load(pick, vad: vad)
                guard hearing == pick else { return }
                logger.info("\(pick.id, privacy: .public) loaded in \(ContinuousClock.now - started, privacy: .public)")
                transcriber = loaded
                if status == .loading { status = .ready }
            } catch {
                guard hearing == pick else { return }
                hearing = nil
                status = .failed("\(pick.name) did not load: \(error.localizedDescription)")
            }
        }
    }

    /// Switches the talk shortcut; keeps the old one and returns false when another app holds it.
    func rebind(to shortcut: Shortcut) -> Bool {
        guard let slot else { return false }
        let previousProblem = slot.problem
        guard slot.rebind(to: shortcut) else { return false }
        if let previousProblem, status == .failed(previousProblem) {
            status = transcriber == nil ? .loading : .ready
        }
        return true
    }

    /// Lets the shortcut recorder see the talk keys while the person types a new one.
    func pauseHotkey() {
        slot?.unregister()
    }

    func resumeHotkey() {
        slot?.register()
    }

    /// A key edge at `time`, on the hot key's clock.
    func handle(_ edge: HotkeyEdge, at time: Duration) {
        switch edge == .press ? gesture.press(at: time) : gesture.release(at: time) {
        case .start: beginRecording(pressedAt: time)
        case .stop: finishRecording()
        case nil: break
        }
    }

    // Only flips state and shows it: the microphone opens behind the pill, off the main thread.
    private func beginRecording(pressedAt: Duration) {
        let began = ContinuousClock.now
        cancelSend()
        guard let transcriber else { return refuse(notLoadedReason) }
        switch status {
        case .ready, .notice, .sending: break
        case .transcribing: return refuse(Self.stillTranscribing)
        case .loading, .starting, .recording, .failed: return gesture.reset()
        }
        guard transcription == nil else { return refuse(Self.stillTranscribing) }
        do {
            try paster.checkReady()
        } catch {
            return refuse(error.message)
        }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized:
            break
        case .notDetermined:
            gesture.reset()
            Task {
                let granted = await AVCaptureDevice.requestAccess(for: .audio)
                if granted { microphone.use(devices.microphones.current?.id) }
                show(granted ? "Microphone allowed. Press \(preferences.talkShortcut.label) again." : Self.micDenied)
            }
            return
        default:
            return refuse(Self.micDenied)
        }
        onWillBeginTake?()
        voice.stop()
        if preferences.playsListenClick { voice.playClick() }
        noticeTask?.cancel()
        outputMode = .text
        self.pressedAt = pressedAt
        status = .starting
        Task { await openMicrophone(for: transcriber) }
        logger.info("take: \(Self.milliseconds(ContinuousClock.now - began)) ms on the main thread to begin")
    }

    private func openMicrophone(for transcriber: Transcriber) async {
        do throws(MicrophoneError) {
            try await microphone.beginTake(capped: true)
        } catch {
            if status == .starting, error != .closed {
                outputMode = .text
                refuse(error.message)
            }
            return
        }
        guard status == .starting else { return }
        logger.info("take: listening \(Self.milliseconds(Duration.eventNow - self.pressedAt)) ms after the key")
        status = .recording
        transcript.follow(microphone, with: transcriber, dictionary: preferences.dictionary)
    }

    private func finishRecording() {
        guard status.isListening, let transcriber else { return }
        let mode = outputMode
        status = .transcribing
        let live = transcript.stop()
        transcription = Task {
            defer {
                transcription = nil
                outputMode = .text
            }
            let samples = await microphone.endTake()
            await live?.value
            if mode == .dub {
                await dub(samples, with: transcriber)
            } else {
                await paste(.audio(samples), with: transcriber)
            }
        }
    }

    func toggleOutputMode() -> OutputMode? {
        guard status.isListening else { return nil }
        outputMode = outputMode.toggled
        if preferences.tapsOnListen {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
        return outputMode
    }

    func cancelTake() -> Bool {
        guard status.isListening else { return false }
        gesture.cancel()
        transcript.stop()
        microphone.dropTake()
        outputMode = .text
        status = .ready
        logger.info("take: cancelled")
        return true
    }

    var canPasteLast: Bool {
        guard kept != nil, transcriber != nil, transcription == nil else { return false }
        switch status {
        case .ready, .notice: return true
        case .loading, .starting, .recording, .transcribing, .sending, .failed: return false
        }
    }

    func pasteLast() {
        guard canPasteLast, let kept, let transcriber else { return }
        outputMode = .text
        status = .transcribing
        transcription = Task {
            defer { transcription = nil }
            await paste(kept, with: transcriber)
        }
    }

    private func paste(_ take: KeptTake, with transcriber: Transcriber) async {
        let addsVoiceLine = preferences.addsVoiceLine
        let dictionary = preferences.dictionary
        let (kept, outcome) = await take.paste(
            transcribe: {
                let raw = try await transcriber.transcribe($0)
                return PasteText.compose(dictionary.apply(to: raw), addingVoiceLine: addsVoiceLine)
            },
            paste: deliver
        )
        self.kept = kept
        switch outcome {
        case .pasted: sendAfterPasting()
        case .heardNothing: show("Heard nothing.")
        case .failed(let refusal as PasteRefusal): show("\(refusal.message) \(Self.keptNotice)")
        case .failed(let error): show("Transcription failed: \(error.localizedDescription). \(Self.keptNotice)")
        }
    }

    private func dub(_ samples: [Float], with transcriber: Transcriber) async {
        kept = .audio(samples)
        let dictionary = preferences.dictionary
        do {
            let raw = try await transcriber.transcribe(samples)
            let text = dictionary.apply(to: raw).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                kept = nil
                return show("Heard nothing.")
            }
            kept = .text(text)
            let url = try await voice.exportTemporaryDub(text, tone: .normal)
            try await deliverFile(url)
            if status == .transcribing { status = .ready }
        } catch let refusal as PasteRefusal {
            show("\(refusal.message) Text kept in Paste Last Dictation.")
        } catch {
            show("Dub failed: \(error.localizedDescription)")
        }
    }

    private func deliver(_ text: String) async throws {
        switch delivery {
        case .paste: try await paster.paste(text)
        case .log: logger.info("take: heard \(text.count) characters")
        }
    }

    private func deliverFile(_ url: URL) async throws {
        switch delivery {
        case .paste: try await paster.pasteFile(at: url)
        case .log: logger.info("take: dubbed \(url.lastPathComponent, privacy: .public)")
        }
    }

    private func sendAfterPasting() {
        sending = Task {
            await SendCountdown.run(
                enabled: preferences.sendsAfterPasting && delivery == .paste,
                show: { status = .sending($0) },
                sleep: { try await Task.sleep(for: $0) },
                send: {
                    do { try paster.pressReturn() } catch { show(Self.notSent) }
                })
            switch status {
            case .transcribing, .sending: status = .ready
            case .loading, .ready, .starting, .recording, .notice, .failed: break
            }
        }
    }

    func cancelSend() {
        sending?.cancel()
        if case .sending = status { status = .ready }
    }

    private func refuse(_ message: String) {
        gesture.reset()
        show(message)
    }

    func showNotice(_ message: String) {
        show(message)
    }

    var notLoadedReason: String {
        if case .failed(let reason) = status { reason } else { coveredFailure ?? Status.loading.text }
    }

    private func show(_ message: String) {
        noticeTask?.cancel()
        switch status {
        case .failed(let reason): coveredFailure = reason
        case .notice: break
        default: coveredFailure = nil
        }
        status = .notice(message)
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, status == .notice(message) {
                status = Status.afterNotice(covering: coveredFailure, modelLoaded: transcriber != nil)
            }
        }
    }

    static func milliseconds(_ duration: Duration) -> Int {
        Int(duration / .milliseconds(1))
    }

    static let notSent = "Secure input is on. Return not sent."
    static let stillTranscribing = "Still transcribing…"
    static let keptNotice = "Kept: Paste Last Dictation is in the menu."
    private static let noHearing = "No hearing model is downloaded. Open Settings › Models."
    private static let micDenied = "Allow Vocodr in Privacy & Security > Microphone, then try again."
}

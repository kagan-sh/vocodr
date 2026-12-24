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
            if status.isListening != oldValue.isListening {
                voice.hold(status.isListening)
                if preferences.tapsOnListen { Haptics.perform(.levelChange) }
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
    @ObservationIgnored private let annotation: AnnotationSession
    @ObservationIgnored private let hearingReady: ((CatalogEntry) -> Bool)?
    @ObservationIgnored private let loadHearing: (CatalogEntry, CatalogEntry) async throws -> any Transcribing

    @ObservationIgnored private var transcriber: (any Transcribing)?
    var loadedTranscriber: (any Transcribing)? { transcriber }
    var isTranscribing: Bool { transcription != nil }
    @ObservationIgnored var onWillBeginTake: (() -> Void)?
    /// The hearing model loaded or loading now.
    private(set) var hearing: CatalogEntry?
    var kept = KeptTakes()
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
        paster: Paster, annotation: AnnotationSession, delivery: Delivery = .paste,
        hearingReady: ((CatalogEntry) -> Bool)? = nil,
        loadHearing: ((CatalogEntry, CatalogEntry) async throws -> any Transcribing)? = nil
    ) {
        self.voice = voice
        self.preferences = preferences
        self.devices = devices
        self.library = library
        self.microphone = microphone
        self.paster = paster
        self.annotation = annotation
        self.delivery = delivery
        self.hearingReady = hearingReady
        self.loadHearing = loadHearing ?? { try await Transcriber.load($0, vad: $1) }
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
        let ready = catalog.entries(of: .hearing).filter { hearingReady?($0) ?? library.isReady($0) }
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
                let loaded = try await loadHearing(pick, vad)
                guard hearing == pick else { return }
                logger.info("\(pick.id, privacy: .public) loaded in \(ContinuousClock.now - started, privacy: .public)")
                transcriber = loaded
                status = status.afterLoading(shortcutProblem: slot?.problem)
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

    func startTakeWithDrawing() {
        let began = ContinuousClock.now
        guard let transcriber = readyToBegin() else { return }
        guard annotation.requestScreenPermission() else { return }
        gesture.latch()
        startRecording(transcriber, pressedAt: .eventNow, drawing: true, began: began)
    }

    // Only flips state and shows it: the microphone opens behind the pill, off the main thread.
    private func beginRecording(pressedAt: Duration) {
        let began = ContinuousClock.now
        guard let transcriber = readyToBegin() else { return }
        startRecording(transcriber, pressedAt: pressedAt, drawing: false, began: began)
    }

    private func readyToBegin() -> (any Transcribing)? {
        cancelSend()
        guard let transcriber else {
            refuse(notLoadedReason)
            return nil
        }
        switch status {
        case .ready, .notice, .sending: break
        case .transcribing:
            refuse(Self.stillTranscribing)
            return nil
        case .loading, .starting, .recording, .failed:
            gesture.reset()
            return nil
        }
        guard transcription == nil else {
            refuse(Self.stillTranscribing)
            return nil
        }
        do {
            try paster.checkReady()
        } catch {
            refuse(error.message)
            return nil
        }
        switch Microphone.access {
        case .allowed:
            return transcriber
        case .notAsked:
            gesture.reset()
            Task {
                let granted = await microphone.requestAccess(device: devices.microphones.current?.id)
                show(
                    granted
                        ? "Microphone allowed. Press \(preferences.talkShortcut.label) again."
                        : Microphone.deniedNotice)
            }
            return nil
        case .denied:
            refuse(Microphone.deniedNotice)
            return nil
        }
    }

    private func startRecording(
        _ transcriber: any Transcribing, pressedAt: Duration, drawing: Bool, began: ContinuousClock.Instant
    ) {
        onWillBeginTake?()
        annotation.beginTake(drawing: drawing)
        voice.stop()
        voice.play(.press)
        noticeTask?.cancel()
        outputMode = .text
        self.pressedAt = pressedAt
        status = .starting
        Task { await openMicrophone(for: transcriber) }
        logger.info("take: \(Self.milliseconds(ContinuousClock.now - began)) ms on the main thread to begin")
    }

    private func openMicrophone(for transcriber: any Transcribing) async {
        do throws(MicrophoneError) {
            try await microphone.beginTake(capped: true)
        } catch {
            if status == .starting, error != .closed {
                annotation.cancelTake()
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
        let finishing = Task { await annotation.finishTake() }
        transcription = Task {
            defer {
                transcription = nil
                outputMode = .text
            }
            let heard = await microphone.endTake()
            let marks = await finishing.value
            let relative = marks.map {
                Mark(sample: $0.sample - heard.first, photo: $0.photo, number: $0.number)
            }
            await live?.value
            if mode == .dub {
                await dub(heard.samples, marks: relative, with: transcriber)
            } else {
                await paste(.audio(heard.samples, marks: relative), as: nil, with: transcriber)
            }
        }
    }

    func toggleOutputMode() {
        guard status.isListening else { return }
        outputMode = outputMode.toggled
        if preferences.tapsOnListen {
            Haptics.perform(.alignment)
        }
    }

    func cancelTake() -> Bool {
        guard status.isListening else { return false }
        gesture.cancel()
        transcript.stop()
        annotation.cancelTake()
        microphone.dropTake()
        outputMode = .text
        status = .ready
        logger.info("take: cancelled")
        return true
    }

    var canPasteKept: Bool {
        guard !kept.entries.isEmpty, transcriber != nil, transcription == nil else { return false }
        switch status {
        case .ready, .notice: return true
        case .loading, .starting, .recording, .transcribing, .sending, .failed: return false
        }
    }

    func paste(_ entry: KeptTakes.Entry) {
        guard canPasteKept, let transcriber else { return }
        outputMode = .text
        status = .transcribing
        transcription = Task {
            defer { transcription = nil }
            await paste(entry.take, as: entry.id, with: transcriber)
        }
    }

    private func paste(_ take: KeptTake, as id: Int?, with transcriber: any Transcribing) async {
        let dictionary = preferences.dictionary
        let (left, outcome) = await take.paste(
            transcribe: { samples, marks in
                let transcript = try await transcriber.transcribe(samples)
                let message = transcript.message(marks: marks, dictionary: dictionary)
                return message.text.isEmpty && message.photos.isEmpty ? nil : message
            },
            paste: deliver
        )
        if let id { kept.update(id, to: left) } else if let left { kept.add(left) }
        switch outcome {
        case .pasted: sendAfterPasting()
        case .heardNothing: show("Heard nothing.")
        case .failed(let refusal as PasteRefusal): show("\(refusal.message) \(Self.keptNotice)")
        case .failed(let error): show("Transcription failed: \(error.localizedDescription). \(Self.keptNotice)")
        }
    }

    private func dub(_ samples: [Float], marks: [Mark], with transcriber: any Transcribing) async {
        let id = kept.add(.audio(samples, marks: marks))
        let dictionary = preferences.dictionary
        do {
            let text = try await transcriber.transcribe(samples).message(marks: [], dictionary: dictionary).text
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                kept.update(id, to: nil)
                return show("Heard nothing.")
            }
            kept.update(id, to: .message(Message(photos: marks.map(\.photo), text: text)))
            let url = try await voice.exportTemporaryDub(text, tone: .normal)
            try await deliverFile(url)
            if status == .transcribing { status = .ready }
        } catch let refusal as PasteRefusal {
            show("\(refusal.message) Text kept in Paste Last Dictation.")
        } catch {
            show("Dub failed: \(error.localizedDescription)")
        }
    }

    private func deliver(_ message: Message) async throws {
        switch delivery {
        case .paste: try await paster.paste(message, addingVoiceLine: preferences.addsVoiceLine)
        case .log: logger.info("take: heard \(message.text.count) characters, \(message.photos.count) photos")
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
}

import AppKit
import AVFoundation
import CappuccinoCore
import Observation
import OSLog

@MainActor
@Observable
final class Dictation {
    private(set) var status = Status.loading {
        didSet {
            let listening = status == .recording
            voice.hold(listening)
            if listening != (oldValue == .recording), preferences.tapsOnListen {
                NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            }
        }
    }

    /// The words heard so far in this take.
    let transcript = LiveTranscript()

    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let devices: AudioDevices
    @ObservationIgnored private let library: ModelLibrary

    @ObservationIgnored private var transcriber: Transcriber?
    /// The hearing model loaded or loading now.
    private(set) var hearing: CatalogEntry?
    @ObservationIgnored private var gesture = HotkeyGesture()
    @ObservationIgnored private let recorder = Recorder()
    @ObservationIgnored private var hotkey: Hotkey?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?

    init(voice: Voice, preferences: Preferences, devices: AudioDevices, library: ModelLibrary) {
        self.voice = voice
        self.preferences = preferences
        self.devices = devices
        self.library = library
    }

    var meter: LevelMeter {
        recorder.meter
    }

    func start() {
        let hotkey = Hotkey(id: 1) { [weak self] edge in self?.handle(edge) }
        if hotkey.register(preferences.talkShortcut) != noErr {
            status = .failed(Self.taken(preferences.talkShortcut))
        }
        self.hotkey = hotkey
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
        if status == .failed(Self.noHearing) { status = .loading }
        Task {
            do {
                let started = ContinuousClock.now
                let loaded = try await Transcriber.load(pick, vad: vad)
                guard hearing == pick else { return }
                Logger(subsystem: "sh.kagan.cappuccino", category: "hearing")
                    .info("\(pick.id, privacy: .public) loaded in \(ContinuousClock.now - started, privacy: .public)")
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
        guard let hotkey else { return false }
        guard hotkey.register(shortcut) == noErr else {
            _ = hotkey.register(preferences.talkShortcut)
            return false
        }
        if status == .failed(Self.taken(preferences.talkShortcut)) { status = transcriber == nil ? .loading : .ready }
        preferences.talkShortcut = shortcut
        return true
    }

    /// Lets the shortcut recorder see the talk keys while the person types a new one.
    func pauseHotkey() {
        hotkey?.unregister()
    }

    func resumeHotkey() {
        _ = hotkey?.register(preferences.talkShortcut)
    }

    var canToggle: Bool {
        switch status {
        case .ready, .notice, .recording: true
        case .loading, .transcribing, .failed: false
        }
    }

    func toggle() {
        act(on: gesture.toggle())
    }

    private func handle(_ edge: HotkeyEdge) {
        let now = ContinuousClock.now
        act(on: edge == .press ? gesture.press(at: now) : gesture.release(at: now))
    }

    private func act(on action: HotkeyAction?) {
        switch action {
        case .start:
            voice.stop()
            beginRecording()
        case .stop: finishRecording()
        case nil: break
        }
    }

    private func beginRecording() {
        guard let transcriber else { return refuse(Status.loading.text) }
        switch status {
        case .ready, .notice: break
        case .loading, .recording, .transcribing, .failed: return gesture.reset()
        }
        do {
            try Paster.checkReady()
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
                show(granted ? "Microphone allowed. Press \(preferences.talkShortcut.label) again." : Self.micDenied)
            }
            return
        default:
            return refuse(Self.micDenied)
        }
        do {
            try recorder.start(on: devices.microphones.current?.id)
            if preferences.playsListenClick { playClick() }
            noticeTask?.cancel()
            status = .recording
            transcript.follow(recorder, with: transcriber)
        } catch {
            refuse("The microphone did not start: \(error.localizedDescription)")
        }
    }

    private func finishRecording() {
        guard status == .recording else { return }
        transcript.stop()
        let samples = recorder.stop()
        guard let transcriber else { return }
        status = .transcribing
        Task {
            do {
                guard let text = PasteText.compose(
                    try await transcriber.transcribe(samples), addingVoiceLine: preferences.addsVoiceLine
                ) else {
                    return show("Heard nothing.")
                }
                try await Paster.paste(text)
                status = .ready
            } catch let refusal as PasteRefusal {
                show(refusal.message)
            } catch {
                show("Transcription failed: \(error.localizedDescription)")
            }
        }
    }

    private func playClick() {
        guard let click = NSSound(named: "Tink")?.copy() as? NSSound else { return }
        click.volume = 0.25
        click.playbackDeviceIdentifier = devices.speakers.current?.uid
        click.play()
    }

    private func refuse(_ message: String) {
        gesture.reset()
        show(message)
    }

    private func show(_ message: String) {
        noticeTask?.cancel()
        status = .notice(message)
        noticeTask = Task {
            try? await Task.sleep(for: .seconds(3))
            if !Task.isCancelled, status == .notice(message) { status = transcriber == nil ? .loading : .ready }
        }
    }

    private static func taken(_ shortcut: Shortcut) -> String {
        "\(shortcut.label) is taken by another app. Pick another in Settings."
    }

    private static let noHearing = "No hearing model is downloaded. Open Settings › Models."
    private static let micDenied = "Allow Cappuccino in Privacy & Security > Microphone, then try again."
}

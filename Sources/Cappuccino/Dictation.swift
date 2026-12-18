import AVFoundation
import CappuccinoCore
import Observation

@MainActor
@Observable
final class Dictation {
    private(set) var status = Status.loading {
        didSet {
            overlay.setVisible(status.showsOverlay)
            voice.hold(status == .recording)
        }
    }

    @ObservationIgnored private let voice: Voice

    @ObservationIgnored private var transcriber: Transcriber?
    @ObservationIgnored private var gesture = HotkeyGesture()
    @ObservationIgnored private let recorder = Recorder()
    @ObservationIgnored private var hotkey: Hotkey?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private lazy var overlay = OverlayPanel(dictation: self)

    init(voice: Voice) {
        self.voice = voice
    }

    func start() {
        let hotkey = Hotkey { [weak self] edge in self?.handle(edge) }
        if hotkey.register(.talk) != noErr {
            status = .failed("\(Shortcut.talk.label) is taken by another app.")
        }
        self.hotkey = hotkey
        Task {
            do {
                transcriber = try await Transcriber.load()
                if status == .loading { status = .ready }
            } catch {
                status = .failed("The speech model did not load: \(error.localizedDescription)")
            }
        }
    }

    private func handle(_ edge: HotkeyEdge) {
        let now = ContinuousClock.now
        switch edge == .press ? gesture.press(at: now) : gesture.release(at: now) {
        case .start:
            voice.stop()
            beginRecording()
        case .stop: finishRecording()
        case nil: break
        }
    }

    private func beginRecording() {
        guard transcriber != nil else { return refuse(Status.loading.text) }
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
                show(granted ? "Microphone allowed. Press \(Shortcut.talk.label) again." : Self.micDenied)
            }
            return
        default:
            return refuse(Self.micDenied)
        }
        do {
            try recorder.start()
            noticeTask?.cancel()
            status = .recording
        } catch {
            refuse("The microphone did not start: \(error.localizedDescription)")
        }
    }

    private func finishRecording() {
        guard status == .recording else { return }
        let samples = recorder.stop()
        guard let transcriber else { return }
        status = .transcribing
        Task {
            do {
                guard let text = PasteText.compose(try await transcriber.transcribe(samples)) else {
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

    private static let micDenied = "Allow Cappuccino in Privacy & Security > Microphone, then try again."
}

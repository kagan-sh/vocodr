import AVFoundation
import Observation

/// A live microphone level for the Sound page. Runs only while that page is shown, and only
/// when the microphone is already allowed: opening Settings never asks for it.
@MainActor
@Observable
final class MicLevel {
    enum State: Equatable {
        case off
        case running
        case notAllowed
    }

    private(set) var level: Float = 0
    private(set) var state = State.off
    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private var watcher: Int?

    init(microphone: Microphone) {
        self.microphone = microphone
    }

    func start() {
        guard state != .running else { return }
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            state = .notAllowed
            return
        }
        state = .running
        watcher = microphone.watchLevel { [weak self] level in
            guard let self, state == .running else { return }
            self.level = level
        }
    }

    func stop() {
        guard state == .running else { return }
        if let watcher { microphone.stopWatchingLevel(watcher) }
        watcher = nil
        level = 0
        state = .off
    }
}

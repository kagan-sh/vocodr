import AVFoundation
import Observation

/// A live microphone level for the Sound page. Runs only while that page is open, and only
/// when the microphone is already allowed: opening Settings never asks for it.
@MainActor
@Observable
final class MicLevel {
    enum State: Equatable {
        case off
        case running
        case notAllowed
        case failed
    }

    private(set) var level: Float = 0
    private(set) var state = State.off
    @ObservationIgnored private var engine: AVAudioEngine?

    func start(on device: AudioDeviceID?) {
        stop()
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
            state = .notAllowed
            return
        }
        do {
            engine = try MicrophoneEngine.start(on: device, tap: Self.tapBlock { [weak self] level in
                Task { @MainActor in self?.level = level }
            })
            state = .running
        } catch {
            state = .failed
        }
    }

    func stop() {
        if let engine { MicrophoneEngine.stop(engine) }
        engine = nil
        level = 0
        state = .off
    }

    // Built outside the main actor: the tap runs on an audio thread.
    private nonisolated static func tapBlock(_ report: @escaping @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            if let level = Loudness.levels(of: buffer, parts: 1).first { report(level) }
        }
    }
}

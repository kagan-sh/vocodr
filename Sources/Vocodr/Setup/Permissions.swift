import AVFoundation
import ApplicationServices
import Observation
import VocodrCore

/// The microphone and Accessibility grants as setup shows them. macOS does not say when they change,
/// so setup calls `refresh()` while a step that shows them is on screen.
@MainActor
@Observable
final class Permissions {
    private(set) var microphone = SetupState.Access.notAsked
    private(set) var canPaste = false

    init() {
        refresh()
    }

    func refresh() {
        let microphone: SetupState.Access =
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized: .allowed
            case .notDetermined: .notAsked
            default: .denied
            }
        if microphone != self.microphone { self.microphone = microphone }
        let canPaste = AXIsProcessTrusted()
        if canPaste != self.canPaste { self.canPaste = canPaste }
    }
}

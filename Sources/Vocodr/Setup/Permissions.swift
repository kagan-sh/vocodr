import ApplicationServices
import Observation
import VocodrCore

/// The microphone, Accessibility and Screen Recording grants as setup shows them. macOS does not say
/// when they change, so setup calls `refresh()` while a step that shows them is on screen.
@MainActor
@Observable
final class Permissions {
    private(set) var microphone = SetupState.Access.notAsked
    private(set) var canPaste = false
    private(set) var screenRecording = false
    @ObservationIgnored private let annotation: AnnotationSession

    init(annotation: AnnotationSession) {
        self.annotation = annotation
    }

    func refresh() {
        let microphone = Microphone.access
        if microphone != self.microphone { self.microphone = microphone }
        let canPaste = AXIsProcessTrusted()
        if canPaste != self.canPaste { self.canPaste = canPaste }
        let screenRecording = annotation.hasScreenRecordingPermission
        if screenRecording != self.screenRecording { self.screenRecording = screenRecording }
    }
}

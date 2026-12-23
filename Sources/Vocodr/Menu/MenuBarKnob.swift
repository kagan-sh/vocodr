import AppKit
import Observation
import VocodrCore

/// Which drawn frame the menu bar knob shows. While Vocodr listens or speaks it steps through
/// `KnobSweep` four times a second; idle, or with Reduce Motion on, it is still and nothing ticks.
/// A clock view inside the MenuBarExtra label would update the status item without pause.
@MainActor
@Observable
final class MenuBarKnob {
    private static let interval = Duration.milliseconds(250)

    /// nil while the knob is still.
    private(set) var frame: Int?
    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let callMode: CallModeController
    @ObservationIgnored private var sweep: Task<Void, Never>?

    init(dictation: Dictation, voice: Voice, callMode: CallModeController) {
        self.dictation = dictation
        self.voice = voice
        self.callMode = callMode
        follow()
    }

    private func follow() {
        let isActive = withObservationTracking {
            dictation.status.isListening || callMode.isListening || voice.isSpeaking
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        let sweeps = isActive && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard sweeps != (sweep != nil) else { return }
        sweep?.cancel()
        sweep = nil
        frame = nil
        guard sweeps else { return }
        sweep = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                self?.frame = KnobSweep.frame(at: tick)
                tick += 1
                try? await Task.sleep(for: Self.interval)
            }
        }
    }
}

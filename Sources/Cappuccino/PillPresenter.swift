import AppKit
import Carbon.HIToolbox
import CappuccinoCore
import Observation
import OSLog
import SwiftUI

/// Shows the pill for what dictation and the voice are doing, takes Esc while the voice speaks,
/// and tells VoiceOver when the pill changes.
@MainActor
@Observable
final class PillPresenter {
    private static let fade = 0.2

    private(set) var pill = Pill.idle
    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private lazy var panel = PillPanel(content: PillView(presenter: self, dictation: dictation, voice: voice))
    @ObservationIgnored private lazy var escape = Hotkey(id: 2) { [weak self] edge in
        if edge == .press { self?.voice.stop() }
    }

    init(dictation: Dictation, voice: Voice) {
        self.dictation = dictation
        self.voice = voice
        follow()
    }

    private func follow() {
        let next = withObservationTracking {
            Pill(status: dictation.status, isSpeaking: voice.isSpeaking)
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        guard next != pill else { return }
        if next.takesEscape != pill.takesEscape { takeEscape(next.takesEscape) }
        pill = next
        if let announcement = next.announcement {
            AccessibilityNotification.Announcement(announcement).post()
        }
        next == .idle ? fadeOut() : fadeIn()
    }

    private func takeEscape(_ take: Bool) {
        guard take else { return escape.unregister() }
        let status = escape.register(keyCode: UInt32(kVK_Escape), modifiers: [])
        if status != noErr {
            Logger(subsystem: "sh.kagan.cappuccino", category: "pill").error("Esc is taken: \(status)")
        }
    }

    private func fadeIn() {
        guard !panel.isVisible || panel.alphaValue < 1 else { return }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.show()
        }
        NSAnimationContext.runAnimationGroup { $0.duration = Self.fade; panel.animator().alphaValue = 1 }
    }

    private func fadeOut() {
        let panel = panel
        NSAnimationContext.runAnimationGroup { $0.duration = Self.fade; panel.animator().alphaValue = 0 } completionHandler: { [weak self] in
            Task { @MainActor in
                if self?.pill == .idle { panel.orderOut(nil) }
            }
        }
    }
}

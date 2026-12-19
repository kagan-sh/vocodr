import AppKit
import Carbon.HIToolbox
import OSLog
import Observation
import SwiftUI
import VocodrCore

/// Shows the pill for what dictation and the voice are doing, takes Esc while the pill offers it, and
/// tells VoiceOver when the pill changes.
@MainActor
@Observable
final class PillPresenter {
    private static let fade = 0.2

    private(set) var pill = Pill.idle
    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private lazy var panel = makePanel()
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "pill")
    @ObservationIgnored private lazy var escape = Hotkey(id: 2) { [weak self] edge, _ in
        guard edge == .press, let self else { return }
        switch pill {
        case .listening:
            if dictation.cancelTake() { AccessibilityNotification.Announcement("Cancelled").post() }
        case .sending: dictation.cancelSend()
        case .idle, .working, .speaking, .message: voice.stop()
        }
    }

    init(dictation: Dictation, voice: Voice, preferences: Preferences) {
        self.dictation = dictation
        self.voice = voice
        self.preferences = preferences
        follow()
        warm()
    }

    // Builds the panel and its glass now, so the first press does not wait for them.
    private func warm() {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.orderOut(nil)
    }

    private func makePanel() -> PillPanel {
        PillPanel(content: PillView(presenter: self, dictation: dictation, voice: voice))
    }

    private func follow() {
        let next = withObservationTracking {
            Pill(status: dictation.status, isSpeaking: voice.isSpeaking, voiceNotice: voice.stallNotice)
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        guard next != pill else { return }
        let talk = preferences.talkShortcut
        let escapes = next.escapeModifiers(talk: talk)
        if escapes != pill.escapeModifiers(talk: talk) { takeEscape(escapes) }
        pill = next
        if let announcement = next.announcement {
            AccessibilityNotification.Announcement(announcement).post()
        }
        next == .idle ? fadeOut() : fadeIn()
        if next == .listening {
            logger.info(
                "take: pill shown \(Dictation.milliseconds(Duration.eventNow - self.dictation.pressedAt)) ms after the key"
            )
        }
    }

    private func takeEscape(_ modifiers: Set<ShortcutModifiers>) {
        guard !modifiers.isEmpty else { return escape.unregister() }
        let status = escape.register(keyCode: UInt32(kVK_Escape), modifiers: modifiers)
        if status != noErr { logger.error("Esc is taken: \(status)") }
    }

    private func fadeIn() {
        guard !panel.isVisible || panel.alphaValue < 1 else { return }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.show()
            if !panel.isOnActiveSpace {
                logger.notice("pill pinned to another Space; a new window joins every Space")
                panel.orderOut(nil)
                panel = makePanel()
                panel.alphaValue = 0
                panel.show()
            }
        }
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.fade
            panel.animator().alphaValue = 1
        }
    }

    private func fadeOut() {
        let panel = panel
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.fade
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                if self?.pill == .idle { panel.orderOut(nil) }
            }
        }
    }
}

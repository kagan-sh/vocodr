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
    @ObservationIgnored private let callMode: CallModeController
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private lazy var panel = makePanel()
    @ObservationIgnored private var isFadingOut = false
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "pill")
    @ObservationIgnored private var escapeGesture = EscapeGesture()
    @ObservationIgnored private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var shortcuts = PillShortcuts(pill: .idle, talk: .talk)
    @ObservationIgnored private lazy var escape = Hotkey(id: 2) { [weak self] edge, time in
        guard edge == .press, let self else { return }
        switch pill {
        case .listening:
            if dictation.cancelTake() { AccessibilityNotification.Announcement("Cancelled").post() }
        case .sending: dictation.cancelSend()
        case .speaking:
            switch escapeGesture.press(at: time) {
            case .skipCurrent: voice.skipCurrent()
            case .stopAll: voice.stop()
            }
        case .call:
            callMode.stop()
            AccessibilityNotification.Announcement("Call mode ended").post()
        case .idle, .working, .message: voice.stop()
        }
    }
    @ObservationIgnored private lazy var tab = Hotkey(id: 3) { [weak self] edge, _ in
        guard edge == .press, let self, case .listening = pill else { return }
        _ = dictation.toggleOutputMode()
    }

    init(dictation: Dictation, voice: Voice, callMode: CallModeController, preferences: Preferences) {
        self.dictation = dictation
        self.voice = voice
        self.callMode = callMode
        self.preferences = preferences
        follow()
        followPosition()
        warm()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.panel.reclampToScreen()
            }
        }
    }

    // Builds the panel and its glass now, so the first press does not wait for them.
    private func warm() {
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        panel.orderOut(nil)
    }

    private func makePanel() -> PillPanel {
        let panel = PillPanel(content: PillView(presenter: self, dictation: dictation, voice: voice))
        panel.onMove = { [weak self] position in
            self?.preferences.pillPosition = position
        }
        panel.onRecenter = { [weak self] in
            self?.recenter()
        }
        panel.onDragEnd = { [weak self] in
            if self?.pill == .idle { self?.fadeOut() }
        }
        return panel
    }

    func pillDidResize(to size: CGSize) {
        panel.updatePillSize(size)
    }

    private func recenter() {
        if preferences.pillPosition != nil {
            preferences.pillPosition = nil
        } else if panel.isVisible {
            panel.recenter(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
    }

    private func followPosition() {
        let position = withObservationTracking {
            preferences.pillPosition
        } onChange: { [weak self] in
            Task { @MainActor in self?.followPosition() }
        }
        if position == nil, panel.isVisible {
            panel.recenter(animated: !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        }
    }

    private func follow() {
        let (next, talk) = withObservationTracking {
            (
                Pill(
                    status: dictation.status, isSpeaking: voice.isSpeaking, speaking: voice.speakingState,
                    callPhase: callMode.phase, voiceNotice: voice.stallNotice, outputMode: dictation.outputMode),
                preferences.talkShortcut
            )
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        let current = PillShortcuts(pill: next, talk: talk)
        if current.escapes != shortcuts.escapes { takeEscape(current.escapes) }
        if current.tabs != shortcuts.tabs { takeTab(current.tabs) }
        shortcuts = current
        guard next != pill else { return }
        if case .speaking = next {} else { escapeGesture.reset() }
        let previous = pill
        let wasListening = if case .listening = previous { true } else { false }
        pill = next
        if case .listening(let mode) = next, wasListening {
            AccessibilityNotification.Announcement(mode == .dub ? "Dub mode" : "Text mode").post()
        } else if case .speaking(let prev) = previous, case .speaking(let curr) = next, prev.speaker == curr.speaker {
            if curr.queued > prev.queued {
                AccessibilityNotification.Announcement("\(curr.queued) waiting").post()
            }
        } else if case .call(_, let previousNotice) = previous, case .call(_, let currentNotice) = next {
            if currentNotice != previousNotice, let currentNotice {
                AccessibilityNotification.Announcement(currentNotice).post()
            }
        } else if let announcement = next.announcement {
            AccessibilityNotification.Announcement(announcement).post()
        }
        next == .idle ? fadeOut() : fadeIn()
        if case .listening = next, !wasListening {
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

    private func takeTab(_ modifiers: Set<ShortcutModifiers>) {
        guard !modifiers.isEmpty else { return tab.unregister() }
        let status = tab.register(keyCode: UInt32(kVK_Tab), modifiers: modifiers)
        if status != noErr { logger.error("Tab is taken: \(status)") }
    }

    private func fadeIn() {
        let wasFadingOut = isFadingOut
        isFadingOut = false
        guard !panel.isVisible || wasFadingOut || panel.alphaValue < 1 else { return }
        if !panel.isVisible {
            panel.alphaValue = 0
            panel.show(at: preferences.pillPosition)
            if !panel.isOnActiveSpace {
                logger.notice("pill pinned to another Space; a new window joins every Space")
                panel.orderOut(nil)
                panel = makePanel()
                panel.alphaValue = 0
                panel.show(at: preferences.pillPosition)
            }
        }
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.fade
            panel.animator().alphaValue = 1
        }
    }

    private func fadeOut() {
        guard !panel.isDragging else { return }
        isFadingOut = true
        let panel = panel
        NSAnimationContext.runAnimationGroup {
            $0.duration = Self.fade
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                if self?.pill == .idle {
                    self?.isFadingOut = false
                    panel.orderOut(nil)
                }
            }
        }
    }
}

import AppKit
import Carbon.HIToolbox
import OSLog
import Observation
import SwiftUI
import VocodrCore

/// Shows the pill or the square for what dictation and the voice are doing, takes Esc while the pill offers
/// it, and tells VoiceOver when the pill changes.
@MainActor
@Observable
final class PillPresenter {
    private static let panelSize = NSSize(width: 560, height: 96)

    private(set) var pill = Pill.idle
    private(set) var displayedPill = Pill.idle
    private(set) var morphs = false
    @ObservationIgnored private let dictation: Dictation
    @ObservationIgnored private let voice: Voice
    @ObservationIgnored private let callMode: CallModeController
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let annotation: AnnotationSession
    @ObservationIgnored private lazy var window = FloatingWindow(
        position: { [preferences] in preferences.pillPosition }, makePanel: { [unowned self] in makePanel() })
    @ObservationIgnored private var square: SquareWindow?
    @ObservationIgnored private var shownPill = Pill.idle
    @ObservationIgnored private var shownLook: Look?
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "pill")
    @ObservationIgnored private var escapeGesture = EscapeGesture()
    @ObservationIgnored private var screenObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var shortcuts = PillShortcuts(pill: .idle, talk: .talk)
    @ObservationIgnored private lazy var escape = Hotkey(id: 2) { [weak self] edge, time in
        guard edge == .press, let self else { return }
        if annotation.isDrawing {
            annotation.turnDrawingOff()
            return
        }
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
        dictation.toggleOutputMode()
    }
    @ObservationIgnored private lazy var mute = Hotkey(id: 5) { [weak self] edge, _ in
        guard edge == .press else { return }
        self?.callMode.toggleMute()
    }
    @ObservationIgnored private lazy var undo = Hotkey(id: 6) { [weak self] edge, _ in
        guard edge == .press else { return }
        self?.annotation.undoLast()
    }

    init(
        dictation: Dictation, voice: Voice, callMode: CallModeController, preferences: Preferences,
        annotation: AnnotationSession
    ) {
        self.dictation = dictation
        self.voice = voice
        self.callMode = callMode
        self.preferences = preferences
        self.annotation = annotation
        follow()
        followPosition()
        warm()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.window.panel.reclampToScreen()
            }
        }
    }

    // Builds the panel and its glass now, so the first press does not wait for them.
    private func warm() {
        _ = Grain.tile
        _ = Logo.menuBarSweep
        displayedPill = .listening(.text)
        window.warm()
        displayedPill = .idle
    }

    private func makePanel() -> FloatingPanel {
        let host = NSHostingView(
            rootView: PillView(
                presenter: self, dictation: dictation, voice: voice, annotation: annotation,
                preferences: preferences))
        host.sizingOptions = []
        let panel = FloatingPanel(content: host, size: Self.panelSize, bottomInset: PillView.inset)
        panel.onMove = { [weak self] position in
            self?.preferences.pillPosition = position
        }
        panel.onRecenter = { [weak self] in
            self?.recenter()
        }
        panel.onClick = { [weak self] in
            guard let self, case .call = pill else { return }
            callMode.toggleLock()
        }
        panel.onDragEnd = { [weak self] in
            if self?.shownPill == .idle { self?.hidePill() }
        }
        return panel
    }

    func pillDidResize(to size: CGSize) {
        window.panel.updatePillSize(size)
    }

    private func recenter() {
        if preferences.pillPosition != nil {
            preferences.pillPosition = nil
        } else {
            window.recenter()
        }
    }

    private func followPosition() {
        let position = withObservationTracking {
            preferences.pillPosition
        } onChange: { [weak self] in
            Task { @MainActor in self?.followPosition() }
        }
        if position == nil { window.recenter() }
    }

    private func follow() {
        let (next, talk, look, stays, status, drawHint, _, _) = withObservationTracking {
            (
                Pill(
                    status: dictation.status, isSpeaking: voice.isSpeaking, speaking: voice.speakingState,
                    callPhase: callMode.phase, callLock: callMode.lock, voiceNotice: voice.stallNotice,
                    outputMode: dictation.outputMode),
                preferences.talkShortcut, preferences.look, preferences.squareStaysOnScreen,
                annotation.status, preferences.talkAndDraw,
                preferences.squareColor, preferences.squareSize
            )
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        _ = drawHint
        let previous = pill
        if next != previous { pill = next }
        showPill(look == .pill ? next : .idle)
        showSquare(for: next, look: look, stays: stays)
        if next != previous {
            if case .speaking = next {} else { escapeGesture.reset() }
            let wasListening = if case .listening = previous { true } else { false }
            announce(from: previous, to: next, wasListening: wasListening)
            if case .listening = next, !wasListening {
                logger.info(
                    "take: pill shown \(Dictation.milliseconds(Duration.eventNow - self.dictation.pressedAt)) ms after the key"
                )
            }
        }
        let current = PillShortcuts(pill: next, talk: talk, annotation: status)
        if current.escapes != shortcuts.escapes { takeEscape(current.escapes) }
        if current.tabs != shortcuts.tabs { takeTab(current.tabs) }
        if current.offersMute != shortcuts.offersMute { takeMute(current.offersMute) }
        if current.offersUndo != shortcuts.offersUndo { takeUndo(current.offersUndo) }
        shortcuts = current
    }

    private func showSquare(for next: Pill, look: Look, stays: Bool) {
        guard look == .square else {
            square?.hide()
            shownLook = look
            return
        }
        let square =
            square
            ?? SquareWindow(
                dictation: dictation, voice: voice, callMode: callMode, preferences: preferences,
                annotation: annotation)
        self.square = square
        square.applyLook()
        if shownLook == .pill, next == .idle, !stays { square.greet() } else { square.show(next, stays: stays) }
        shownLook = look
    }

    private func showPill(_ next: Pill) {
        guard next != shownPill else { return }
        morphs = shownPill != .idle && !window.isFadingOut
        shownPill = next
        guard next != .idle else { return hidePill() }
        displayedPill = next
        window.show()
    }

    private func hidePill() {
        window.hide { [weak self] in
            self?.morphs = false
            self?.displayedPill = .idle
        }
    }

    private func announce(from previous: Pill, to next: Pill, wasListening: Bool) {
        if case .listening(let mode) = next, wasListening {
            AccessibilityNotification.Announcement(mode == .dub ? "Dub mode" : "Text mode").post()
        } else if case .speaking(let prev) = previous, case .speaking(let curr) = next, prev.speaker == curr.speaker {
            if curr.queued > prev.queued {
                AccessibilityNotification.Announcement("\(curr.queued) waiting").post()
            }
        } else if case .call(let previousPhase, let previousNotice, let previousLock, _) = previous,
            case .call(let currentPhase, let currentNotice, let currentLock, _) = next
        {
            if let change = Pill.muteAnnouncement(from: previousPhase, to: currentPhase) {
                AccessibilityNotification.Announcement(change).post()
            } else if currentNotice != previousNotice, let currentNotice {
                AccessibilityNotification.Announcement(currentNotice).post()
            } else if currentLock != previousLock {
                AccessibilityNotification.Announcement(Pill.lockAnnouncement(currentLock)).post()
            } else if let speech = Pill.callSpeechAnnouncement(from: previous, to: next) {
                AccessibilityNotification.Announcement(speech).post()
            }
        } else if let announcement = next.announcement {
            AccessibilityNotification.Announcement(announcement).post()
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

    private func takeMute(_ offered: Bool) {
        guard offered else { return mute.unregister() }
        let status = mute.register(.mute)
        if status != noErr { logger.error("\(Shortcut.mute.label, privacy: .public) is taken: \(status)") }
    }

    private func takeUndo(_ offered: Bool) {
        guard offered else { return undo.unregister() }
        let status = undo.register(keyCode: 51, modifiers: [[]])
        if status != noErr { logger.error("Delete key is taken: \(status)") }
    }
}

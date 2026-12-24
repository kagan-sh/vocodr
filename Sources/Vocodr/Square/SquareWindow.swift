import AppKit
import Observation
import VocodrCore

@MainActor
final class SquareWindow {
    private let dictation: Dictation
    private let voice: Voice
    private let callMode: CallModeController
    private let preferences: Preferences
    private let annotation: AnnotationSession
    private let view = SquareView()
    private lazy var window = FloatingWindow(
        position: { [preferences] in preferences.squarePosition }, makePanel: { [unowned self] in makePanel() })
    private lazy var life = SquareLife(
        view: view, mood: { [preferences] in preferences.squareMood },
        drift: { [weak self] in self?.drift() },
        field: { [weak self] in self?.flight.watchingField },
        squareFrame: { [weak self] in self?.window.panel.pillFrame })
    private lazy var flight = SquareFlight(
        view: view, panel: { [unowned self] in window.panel },
        savedHome: { [preferences] in preferences.squarePosition }, onLeft: { [weak self] in self?.hide() })
    private var pill = Pill.idle
    private var stays = false
    private var face: SquareFace?
    private var levels = 0
    private var isCovered = false { didSet { life.isSeen = !isCovered && !isAsleep } }
    private var isAsleep = false { didSet { life.isSeen = !isCovered && !isAsleep } }
    private var observers: [any NSObjectProtocol] = []
    private var generator = SystemRandomNumberGenerator()
    private var lastDragSample: (x: Double, time: Double)?

    init(
        dictation: Dictation, voice: Voice, callMode: CallModeController, preferences: Preferences,
        annotation: AnnotationSession
    ) {
        self.dictation = dictation
        self.voice = voice
        self.callMode = callMode
        self.preferences = preferences
        self.annotation = annotation
        view.setLook(color: preferences.squareColor, size: preferences.squareSize)
        observers = [
            NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.followOcclusion() }
            },
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, self.face != nil else { return }
                    self.window.panel.reclampToScreen()
                }
            },
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.sleep(true) }
            },
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.sleep(false) }
            },
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.followSettings() }
            },
            NotificationCenter.default.addObserver(
                forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.followSettings() }
            },
        ]
        #if DEBUG
            Headless.shared.square = self
        #endif
    }

    func applyLook() {
        let sizeChanged = view.size != preferences.squareSize
        view.setLook(color: preferences.squareColor, size: preferences.squareSize)
        guard sizeChanged else { return }
        window.panel.reconfigure(
            size: view.panelSize, pillSize: view.bodySize, bottomInset: view.bottomInset,
            position: preferences.squarePosition)
        refreshSign()
    }

    func show(_ pill: Pill, stays: Bool) {
        let previous = (pill: self.pill, face: face, stays: self.stays)
        let next = SquareFace(pill)
        self.pill = pill
        self.stays = stays
        guard next != .resting || stays || previous.face != nil else { return }
        view.setAccessibilityLabel(pill.label ?? "Vocodr")
        view.show(next, inCall: isInCall, speaker: SquareSign.speakerColor(for: pill))
        defer { refreshSign() }
        guard next != previous.face || stays != previous.stays else { return }
        if next == .resting, previous.face == .resting, !stays { return flight.leaveNow() }
        face = next
        if previous.face == .resting { window.panel.stopMoving() }
        view.draw(contrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
        appear()
        life.begin(next)
        flight.begin(next, after: previous.pill, leaves: !stays)
        followLevels(of: next)
        followWords()
        if previous.face == .speaking, next == .resting { life.smile() }
    }

    func greet() {
        show(.idle, stays: true)
        stays = false
        flight.begin(.resting, after: .idle, leaves: true)
        life.smile()
    }

    func hide() {
        guard face != nil else { return }
        face = nil
        levels += 1
        view.show(nil, opensRight: true)
        life.end()
        flight.end()
        isCovered = false
        window.panel.stopMoving()
        window.hide {}
    }

    private func recenter() {
        settle()
        window.recenter()
    }

    private func settle() {
        flight.end()
        if face == .resting { flight.begin(.resting, after: .idle, leaves: !stays) }
    }

    private var isInCall: Bool { if case .call = pill { true } else { false } }

    private func appear() {
        let panel = window.panel
        if face == .resting, stays {
            panel.collectionBehavior.remove(.fullScreenAuxiliary)
        } else {
            panel.collectionBehavior.insert(.fullScreenAuxiliary)
        }
        let wasVisible = panel.isVisible
        window.show()
        if !wasVisible { flight.enter() }
    }

    private func refreshSign() {
        guard face != nil, !window.panel.isMoving else { return }
        let square = window.panel.pillFrame
        let middle = window.panel.screen?.visibleFrame.midX ?? square.maxX
        let words = preferences.squareShowsWords ? dictation.transcript.text : ""
        let sign = SquareSign(
            pill, words: words, annotation: annotation.status, talkAndDraw: preferences.talkAndDraw)
        view.show(sign, opensRight: flight.opensRight ?? (square.midX < middle))
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel(
            content: view, size: view.panelSize, bottomInset: view.bottomInset,
            pillSize: view.bodySize, home: .corner)
        panel.onMove = { [weak self] in
            guard let self else { return }
            preferences.squarePosition = $0
            settle()
        }
        panel.onFrameChange = { [weak self] in
            self?.refreshSign()
            self?.followDrag()
        }
        panel.onRecenter = { [weak self] in
            self?.preferences.squarePosition = nil
            self?.recenter()
        }
        panel.onPress = { [weak self] in
            self?.window.panel.stopMoving()
            self?.settle()
        }
        panel.onDragEnd = { [weak self] in
            guard let self else { return }
            lastDragSample = nil
            if face != nil { life.drop() }
            if face == nil { window.hide {} }
        }
        panel.onClick = { [weak self] in
            guard let self else { return }
            if callMode.isActive { callMode.toggleLock() } else if face == .resting { life.smile() }
        }
        return panel.unseen()
    }

    private func followDrag() {
        let panel = window.panel
        let now = CACurrentMediaTime()
        let x = Double(panel.pillFrame.midX)
        guard panel.isDragging else {
            lastDragSample = nil
            return
        }
        if let last = lastDragSample {
            life.drag(velocityX: (x - last.x) / max(now - last.time, 1 / 120))
        }
        lastDragSample = (x, now)
    }

    private func drift() -> (side: Double, duration: Double)? {
        let panel = window.panel
        guard !panel.isDragging, !flight.isAway, let visibleFrame = panel.screen?.visibleFrame else { return nil }
        let size = view.bodySize
        let home = PillPosition.resolvedOrigin(
            for: preferences.squarePosition ?? flight.corner, in: visibleFrame, pillSize: size)
        let target = SquareDrift.target(from: home, in: visibleFrame, size: size, using: &generator)
        let start = panel.pillFrame.origin
        let duration = SquareDrift.duration(over: hypot(target.x - start.x, target.y - start.y))
        panel.movePill(to: target, over: duration)
        return (target.x < start.x ? -1 : 1, duration)
    }

    private func followOcclusion() {
        guard face != nil else { return }
        isCovered = !window.panel.occlusionState.contains(.visible)
        if isCovered, !flight.isAway { window.panel.stopMoving() }
    }

    private func followSettings() {
        guard let face else { return }
        view.draw(contrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
        window.panel.stopMoving()
        life.run()
        followLevels(of: face)
    }

    private func sleep(_ sleeps: Bool) {
        isAsleep = sleeps
        if sleeps { window.panel.stopMoving() }
    }

    private func followLevels(of shown: SquareFace) {
        levels += 1
        let isStill = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        switch shown {
        case .hearing where isStill, .speaking where isStill: view.hear(0.6, as: shown)
        case .hearing: follow(dictation.meter, as: shown, turn: levels)
        case .speaking: follow(voice.meter, as: shown, turn: levels)
        case .resting, .thinking, .waiting, .muted, .alert: break
        }
    }

    private func followWords() {
        guard preferences.squareShowsWords, face == .hearing else { return }
        let turn = levels
        withObservationTracking {
            _ = dictation.transcript.text
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, turn == self.levels else { return }
                self.refreshSign()
                self.followWords()
            }
        }
    }

    private func follow(_ meter: LevelMeter, as shown: SquareFace, turn: Int) {
        guard turn == levels else { return }
        let level = withObservationTracking {
            meter.levels.last ?? 0
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow(meter, as: shown, turn: turn) }
        }
        life.hear(level, as: shown)
    }

    #if DEBUG
        var headlessFace: SquareFace? { face }
        var headlessPill: Pill { pill }
        var headlessStays: Bool { stays }
        var headlessView: SquareView { view }
        var headlessPanel: FloatingPanel { window.panel }
        var headlessAway: Bool { flight.isAway }
    #endif
}

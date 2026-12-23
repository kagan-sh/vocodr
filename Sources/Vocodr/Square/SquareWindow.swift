import AppKit
import Observation
import VocodrCore

@MainActor
final class SquareWindow {
    private static let goodbye = Duration.seconds(1.8)

    var onMove: ((NSRect) -> Void)?
    var frame: NSRect { window.panel.pillFrame }

    private let dictation: Dictation
    private let voice: Voice
    private let callMode: CallModeController
    private let preferences: Preferences
    private let view = SquareView()
    private lazy var window = FloatingWindow(
        position: { [preferences] in preferences.squarePosition }, makePanel: { [unowned self] in makePanel() })
    private lazy var life = SquareLife(
        view: view, mood: { [preferences] in preferences.squareMood },
        drift: { [weak self] in self?.drift() })
    private var face: SquareFace?
    private var levels = 0
    private var leaving: Task<Void, Never>?
    private var isCovered = false { didSet { life.isSeen = !isCovered && !isAsleep } }
    private var isAsleep = false { didSet { life.isSeen = !isCovered && !isAsleep } }
    private var observers: [any NSObjectProtocol] = []
    private var generator = SystemRandomNumberGenerator()

    init(dictation: Dictation, voice: Voice, callMode: CallModeController, preferences: Preferences) {
        self.dictation = dictation
        self.voice = voice
        self.callMode = callMode
        self.preferences = preferences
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
                    self.onMove?(self.frame)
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
    }

    func show(_ pill: Pill, stays: Bool) {
        let next = SquareFace(pill)
        let isCall = if case .call = pill { true } else { false }
        view.setAccessibilityLabel(pill.label ?? "Vocodr")
        guard next != .resting || stays else { return leave() }
        leaving?.cancel()
        leaving = nil
        view.show(next, inCall: isCall)
        guard next != face else { return }
        let previous = face
        face = next
        if previous == .resting { window.panel.stopMoving() }
        view.draw(contrast: NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast)
        appear(resting: next == .resting, from: previous)
        life.begin(next)
        followLevels(of: next)
        if previous == .speaking, next == .resting { life.smile() }
    }

    func hide() {
        leaving?.cancel()
        leaving = nil
        guard face != nil else { return }
        face = nil
        levels += 1
        life.end()
        isCovered = false
        window.panel.stopMoving()
        window.hide {}
    }

    func recenter() {
        window.recenter()
    }

    private func leave() {
        guard face != nil, leaving == nil else { return }
        guard face != .resting else { return hide() }
        face = .resting
        levels += 1
        view.show(.resting, inCall: false)
        window.panel.collectionBehavior.remove(.fullScreenAuxiliary)
        life.begin(.resting)
        life.smile()
        leaving = Task { [weak self] in
            try? await Task.sleep(for: Self.goodbye)
            guard !Task.isCancelled else { return }
            self?.hide()
        }
    }

    private func appear(resting: Bool, from previous: SquareFace?) {
        let panel = window.panel
        if resting {
            panel.collectionBehavior.remove(.fullScreenAuxiliary)
        } else {
            panel.collectionBehavior.insert(.fullScreenAuxiliary)
        }
        let wasVisible = panel.isVisible
        window.show()
        if !wasVisible {
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { view.arrive() }
        } else if previous == .resting, !resting, let front = FrontScreen.find(), front != panel.screen {
            panel.show(at: preferences.squarePosition)
        }
        onMove?(frame)
    }

    private func makePanel() -> FloatingPanel {
        let panel = FloatingPanel(
            content: view, size: SquareView.panelSize, bottomInset: SquareView.bottomInset,
            pillSize: SquareView.bodySize, home: .corner)
        panel.onMove = { [weak self] in self?.preferences.squarePosition = $0 }
        panel.onFrameChange = { [weak self] in
            guard let self, face != nil else { return }
            onMove?(frame)
        }
        panel.onRecenter = { [weak self] in
            self?.preferences.squarePosition = nil
            self?.recenter()
        }
        panel.onPress = { [weak self] in self?.window.panel.stopMoving() }
        panel.onDragEnd = { [weak self] in
            guard let self else { return }
            if face == nil { window.hide {} } else { onMove?(frame) }
        }
        panel.onClick = { [weak self] in
            guard let self else { return }
            if callMode.isActive { callMode.toggleLock() } else if face == .resting { life.smile() }
        }
        return panel
    }

    private func drift() -> (side: Double, duration: Double)? {
        let panel = window.panel
        guard !panel.isDragging, let visibleFrame = panel.screen?.visibleFrame else { return nil }
        let size = SquareView.bodySize
        let home = PillPosition.resolvedOrigin(
            for: preferences.squarePosition ?? .corner, in: visibleFrame, pillSize: size)
        let target = SquareDrift.target(from: home, in: visibleFrame, size: size, using: &generator)
        let start = panel.pillFrame.origin
        let duration = SquareDrift.duration(over: hypot(target.x - start.x, target.y - start.y))
        let origin = PillPosition.panelOrigin(
            forPillOrigin: target, panelSize: panel.frame.size, pillSize: size, bottomInset: SquareView.bottomInset)
        panel.move(to: origin, over: duration)
        return (target.x < start.x ? -1 : 1, duration)
    }

    private func followOcclusion() {
        guard face != nil else { return }
        isCovered = !window.panel.occlusionState.contains(.visible)
        if isCovered { window.panel.stopMoving() }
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

    private func follow(_ meter: LevelMeter, as shown: SquareFace, turn: Int) {
        guard turn == levels else { return }
        let level = withObservationTracking {
            meter.levels.last ?? 0
        } onChange: { [weak self] in
            Task { @MainActor in self?.follow(meter, as: shown, turn: turn) }
        }
        view.hear(level, as: shown)
    }
}

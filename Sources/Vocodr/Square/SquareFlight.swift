import AppKit
import QuartzCore
import VocodrCore

@MainActor
final class SquareFlight {
    private static let typingPause = 3.0
    private(set) var isAway = false
    private(set) var corner = PillPosition.corner
    private(set) var opensRight: Bool?
    var watchingField: CGRect? { isAway ? place?.field : nil }
    private let view: SquareView
    private let panel: () -> FloatingPanel
    private let savedHome: () -> PillPosition?
    private let onLeft: () -> Void
    private var place: TypingPlace?
    private var isLeaving = false
    private var patience = SquarePatience()
    private var search: Task<Void, Never>?
    private var rest: Task<Void, Never>?

    init(
        view: SquareView, panel: @escaping () -> FloatingPanel, savedHome: @escaping () -> PillPosition?,
        onLeft: @escaping () -> Void
    ) {
        self.view = view
        self.panel = panel
        self.savedHome = savedHome
        self.onLeft = onLeft
    }

    func enter() {
        guard !Self.isStill, let exit = exit(from: panel().pillFrame) else { return }
        panel().movePill(to: exit, over: 0)
        isAway = true
        flyHome()
    }

    func begin(_ face: SquareFace, after previous: Pill, leaves: Bool) {
        rest?.cancel()
        if isLeaving {
            isLeaving = false
            flyHome()
        }
        switch face {
        case .hearing:
            guard let app = NSWorkspace.shared.frontmostApplication, app != .current else { return }
            search?.cancel()
            search = Task { [weak self] in
                let found = await TypingPlace.find(in: app.processIdentifier)
                guard !Task.isCancelled, let self else { return }
                place = found
                flyOut()
            }
        case .speaking:
            guard let place else { return }
            search?.cancel()
            search = Task { [weak self] in
                let isShowing = await place.isShowing()
                guard !Task.isCancelled, let self else { return }
                if isShowing { flyOut() } else { flyHome() }
            }
        case .resting:
            search?.cancel()
            let wait = patience.wait(after: previous, at: CACurrentMediaTime())
            rest = Task { [weak self] in
                guard await Self.quiet(after: SquarePatience.idle) else { return }
                if !leaves || wait > SquarePatience.idle { self?.flyHome() }
                guard leaves, await Self.quiet(after: wait - SquarePatience.idle) else { return }
                await self?.leave()
            }
        case .thinking, .waiting, .muted, .alert: break
        }
    }

    func leaveNow() {
        rest?.cancel()
        rest = Task { [weak self] in await self?.leave() }
    }

    func end() {
        search?.cancel()
        rest?.cancel()
        isAway = false
        isLeaving = false
        opensRight = nil
        corner = .corner
    }

    private func leave() async {
        let square = panel().pillFrame
        if !Self.isStill, !panel().isDragging, let exit = exit(from: square) {
            isLeaving = true
            isAway = true
            fly(to: exit)
            let distance = hypot(exit.x - square.minX, exit.y - square.minY)
            try? await Task.sleep(for: .seconds(SquarePerch.duration(over: distance)))
        }
        if !Task.isCancelled { onLeft() }
    }

    private func flyOut() {
        let screens = NSScreen.screens
        let whole = CGSize(
            width: SquareView.bodySize.width / 2 + SquareSignLayer.reach, height: SquareView.bodySize.height)
        guard !Self.isStill, let place,
            let index = PillPosition.screenIndex(holding: place.field, among: screens.map(\.frame)),
            var origin = SquarePerch.origin(
                beside: place.field, caret: place.caret, in: screens[index].visibleFrame, size: whole)
        else { return }
        opensRight = origin.x >= place.field.maxX
        if opensRight == false { origin.x += whole.width - SquareView.bodySize.width }
        isAway = true
        fly(to: origin)
    }

    private func flyHome() {
        guard isAway, let visibleFrame = (panel().screen ?? FrontScreen.find())?.visibleFrame else { return }
        isAway = false
        opensRight = nil
        if let place { corner = SquarePerch.corner(awayFrom: place.field, in: visibleFrame, size: SquareView.bodySize) }
        fly(to: (savedHome() ?? corner).origin(in: visibleFrame, pillSize: SquareView.bodySize))
    }

    private func fly(to origin: CGPoint) {
        let panel = panel()
        guard panel.isVisible, !panel.isDragging else { return }
        let start = panel.pillFrame.origin
        let distance = hypot(origin.x - start.x, origin.y - start.y)
        guard distance > 1 else { return }
        let duration = Self.isStill ? 0 : SquarePerch.duration(over: distance)
        view.show(nil, opensRight: true)
        if duration > 0 {
            let side = origin.x < start.x ? -1.0 : 1.0
            let plan = SquareTravel.plan(
                from: panel.pillFrame, toward: origin, side: side, flight: duration)
            view.fly(plan)
        }
        panel.movePill(to: origin, over: duration)
    }

    private func exit(from square: NSRect) -> CGPoint? {
        guard let screen = panel().screen ?? FrontScreen.find() else { return nil }
        return SquarePerch.exit(
            from: square, screen: screen.frame, others: NSScreen.screens.filter { $0 != screen }.map(\.frame))
    }

    private static func quiet(after seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        while !Task.isCancelled,
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < typingPause
        {
            try? await Task.sleep(for: .seconds(typingPause))
        }
        return !Task.isCancelled
    }

    private static var isStill: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
    }
}

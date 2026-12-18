public enum HotkeyAction: Equatable, Sendable {
    case start
    case stop
}

/// Hold to talk, tap to toggle: a release before `holdThreshold` keeps recording until the next press.
public struct HotkeyGesture: Sendable {
    public static let holdThreshold: Duration = .milliseconds(300)

    private enum Phase {
        case idle
        case holding(since: ContinuousClock.Instant)
        case latched
    }

    private var phase = Phase.idle

    public init() {}

    public mutating func press(at now: ContinuousClock.Instant) -> HotkeyAction? {
        switch phase {
        case .idle:
            phase = .holding(since: now)
            return .start
        case .holding:
            return nil
        case .latched:
            phase = .idle
            return .stop
        }
    }

    public mutating func release(at now: ContinuousClock.Instant) -> HotkeyAction? {
        guard case .holding(let since) = phase else { return nil }
        if now - since >= Self.holdThreshold {
            phase = .idle
            return .stop
        }
        phase = .latched
        return nil
    }

    /// A click on Start or Stop Dictation: starts latched, so the next press stops.
    public mutating func toggle() -> HotkeyAction {
        switch phase {
        case .idle:
            phase = .latched
            return .start
        case .holding, .latched:
            phase = .idle
            return .stop
        }
    }

    public mutating func reset() {
        phase = .idle
    }
}

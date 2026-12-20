public struct LevelPace: Sendable {
    public let interval: Duration
    private var next: ContinuousClock.Instant?

    public init(framesPerSecond: Int = 20) {
        interval = .milliseconds(1000 / max(framesPerSecond, 1))
    }

    public mutating func admit(at now: ContinuousClock.Instant) -> Bool {
        if let next, now < next { return false }
        next = now + interval
        return true
    }
}

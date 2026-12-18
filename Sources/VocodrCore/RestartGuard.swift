/// Whether a voice engine that stopped is started again. One that keeps stopping, before it is ready
/// or soon after, is given up on; one that ran a good while after it was ready starts a fresh count.
public struct RestartGuard: Sendable {
    public static let attempts = 3
    public static let steady: Duration = .seconds(60)

    private var stops = 0
    private var readySince: ContinuousClock.Instant?

    public init() {}

    public mutating func ready(at time: ContinuousClock.Instant) {
        readySince = time
    }

    /// Returns true when the engine should start again.
    public mutating func stopped(at time: ContinuousClock.Instant) -> Bool {
        if let readySince, time - readySince >= Self.steady { stops = 0 }
        readySince = nil
        stops += 1
        return stops < Self.attempts
    }
}

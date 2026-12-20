public struct TakeLimit: Sendable {
    public static let seconds = 600

    public let maxSamples: Int

    public init(sampleRate: Int, seconds: Int = TakeLimit.seconds) {
        maxSamples = max(sampleRate * seconds, 0)
    }

    public func allowed(existing: Int, arriving: Int) -> Int {
        min(max(maxSamples - existing, 0), max(arriving, 0))
    }

    public func isFull(count: Int) -> Bool {
        count >= maxSamples
    }
}

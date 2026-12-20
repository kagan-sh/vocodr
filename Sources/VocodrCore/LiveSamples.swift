public struct LiveSamples: Sendable {
    private var last = 0

    public init() {}

    public mutating func hasNew(at count: Int) -> Bool {
        guard count != last else { return false }
        last = count
        return true
    }
}

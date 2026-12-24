public struct SampleClock: Equatable, Sendable {
    public private(set) var total = 0
    public private(set) var start = 0

    public init() {}

    public mutating func append(_ count: Int) {
        total += max(count, 0)
    }

    public mutating func dropFirst(_ count: Int) {
        start = min(total, start + max(count, 0))
    }

    @discardableResult
    public mutating func drain() -> Int {
        let first = start
        start = total
        return first
    }

    public mutating func reset() {
        start = total
    }
}

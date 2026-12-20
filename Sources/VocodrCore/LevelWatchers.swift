@MainActor
public final class LevelWatchers {
    private var reports: [Int: (Float) -> Void] = [:]
    private var next = 0

    public init() {}

    public var isEmpty: Bool { reports.isEmpty }

    @discardableResult
    public func add(_ report: @escaping (Float) -> Void) -> Int {
        defer { next += 1 }
        reports[next] = report
        return next
    }

    @discardableResult
    public func remove(_ id: Int) -> Bool {
        reports.removeValue(forKey: id) != nil
    }

    public func deliver(_ level: Float) {
        for report in reports.values { report(level) }
    }
}

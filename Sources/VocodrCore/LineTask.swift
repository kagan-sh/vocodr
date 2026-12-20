public struct LineTask: Sendable {
    private var current: (line: Int, task: Task<Void, Never>)?

    public init() {}

    public mutating func begin(line: Int, task: Task<Void, Never>) {
        current = (line, task)
    }

    public mutating func end() {
        current = nil
    }

    public mutating func cancel(through line: Int) {
        if let current, current.line <= line {
            current.task.cancel()
        }
    }

    public mutating func cancelAll() {
        current?.task.cancel()
        current = nil
    }
}

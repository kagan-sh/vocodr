public enum CaptureWait {
    public static let limit: Duration = .seconds(2)

    public static func finishes(
        within limit: Duration = limit, _ operation: @escaping @Sendable () async -> Void
    ) async -> Bool {
        let gate = CaptureGate()
        let work = Task {
            await operation()
            await gate.finish(true)
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            await gate.finish(false)
        }
        let result = await gate.wait()
        timer.cancel()
        if !result { work.cancel() }
        return result
    }
}

private actor CaptureGate {
    private var result: Bool?
    private var waiter: CheckedContinuation<Bool, Never>?

    func finish(_ value: Bool) {
        guard result == nil else { return }
        result = value
        waiter?.resume(returning: value)
        waiter = nil
    }

    func wait() async -> Bool {
        if let result { return result }
        return await withCheckedContinuation { continuation in
            if let result { continuation.resume(returning: result) } else { waiter = continuation }
        }
    }
}

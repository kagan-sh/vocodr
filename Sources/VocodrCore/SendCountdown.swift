public enum SendCountdown {
    public static let seconds = 3

    nonisolated(nonsending) public static func run(
        enabled: Bool,
        show: (Int) -> Void,
        sleep: (Duration) async throws -> Void,
        send: () -> Void
    ) async {
        guard enabled else { return }
        for left in stride(from: seconds, through: 1, by: -1) {
            guard !Task.isCancelled else { return }
            show(left)
            try? await sleep(.seconds(1))
        }
        guard !Task.isCancelled else { return }
        send()
    }
}

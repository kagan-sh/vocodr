public struct LockName: Equatable, Sendable {
    public let app: String
    public let place: String?

    public init(app: String, place: String?) {
        self.app = app
        let trimmed = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.place = trimmed.isEmpty || trimmed.caseInsensitiveCompare(app) == .orderedSame ? nil : trimmed
    }

    public var label: String {
        place.map { "\(app) · \($0)" } ?? app
    }

    public var spoken: String {
        place.map { "\(app), \($0)" } ?? app
    }
}

public enum LockedDelivery {
    public enum Outcome: Equatable, Sendable {
        case delivered
        case gone
        case unreachable
    }

    @MainActor
    public static func run(
        isGone: () -> Bool,
        isFocused: () -> Bool,
        focus: () async -> Bool,
        deliver: () async throws -> Void,
        handBack: () async -> Void
    ) async throws -> Outcome {
        if isGone() { return .gone }
        if isFocused() {
            try await deliver()
            return .delivered
        }
        guard await focus() else {
            await handBack()
            return isGone() ? .gone : .unreachable
        }
        do {
            try await deliver()
        } catch {
            await handBack()
            throw error
        }
        await handBack()
        return .delivered
    }
}

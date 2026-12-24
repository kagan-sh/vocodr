public struct LockName: Equatable, Sendable {
    public let app: String
    public let place: String?
    public let processID: Int32

    public init(app: String, place: String?, processID: Int32) {
        self.app = app
        self.processID = processID
        let trimmed = place?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.place = trimmed.isEmpty || trimmed.caseInsensitiveCompare(app) == .orderedSame ? nil : trimmed
    }

    private static let maxLabelLength = 40

    public var label: String {
        let full = place.map { "\(app) · \($0)" } ?? app
        guard full.count > Self.maxLabelLength else { return full }
        return "\(full.prefix(Self.maxLabelLength - 1))…"
    }

    public var spoken: String {
        place.map { "\(app), \($0)" } ?? app
    }

    public var unlockTitle: String { "Unlock from \(app)" }
}

public enum LockedDelivery {
    public enum Outcome: Equatable, Sendable {
        case delivered
        case gone
        case unreachable
    }

    @MainActor
    public static func run(
        isGone: () async -> Bool,
        isFocused: () async -> Bool,
        focus: () async -> Bool,
        deliver: () async throws -> Void,
        handBack: () async -> Void
    ) async throws -> Outcome {
        if await isFocused() {
            try await deliver()
            return .delivered
        }
        if await isGone() { return .gone }
        guard await focus() else {
            await handBack()
            return await isGone() ? .gone : .unreachable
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

public struct MicrophoneLifecycle: Equatable, Sendable {
    public struct Demand: Equatable, Sendable {
        public let prepared: Bool
        public let running: Bool
        public let generation: UInt64

        public init(prepared: Bool, running: Bool, generation: UInt64) {
            self.prepared = prepared
            self.running = running
            self.generation = generation
        }
    }

    public static let silentCloseResetThreshold: Duration = .milliseconds(800)

    public private(set) var isSleeping = false
    public private(set) var generation: UInt64 = 0

    public init() {}

    public mutating func sleep() {
        isSleeping = true
    }

    public mutating func wake() {
        isSleeping = false
        generation &+= 1
    }

    public func demand(allowed: Bool, active: Bool) -> Demand {
        guard allowed, !isSleeping else {
            return Demand(prepared: false, running: false, generation: generation)
        }
        return Demand(prepared: true, running: active, generation: generation)
    }

    public static func shouldResetCapture(timedOut: Bool, closedBeforeAudioElapsed: Duration?) -> Bool {
        if timedOut { return true }
        if let elapsed = closedBeforeAudioElapsed { return elapsed >= silentCloseResetThreshold }
        return false
    }
}

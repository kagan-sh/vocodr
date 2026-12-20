public struct EscapeGesture: Sendable {
    public static let doublePressWindow: Duration = .milliseconds(400)

    public enum Action: Equatable, Sendable {
        case skipCurrent
        case stopAll
    }

    private var lastPress: Duration?

    public init() {}

    public mutating func press(at time: Duration) -> Action {
        if let previous = lastPress, time >= previous, time - previous <= Self.doublePressWindow {
            lastPress = nil
            return .stopAll
        }
        lastPress = time
        return .skipCurrent
    }

    public mutating func reset() {
        lastPress = nil
    }
}

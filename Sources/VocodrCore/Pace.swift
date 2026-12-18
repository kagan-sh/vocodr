/// How fast the voice speaks, as a playback rate; the pitch stays.
public enum Pace: Double, CaseIterable, Sendable {
    case slower = 0.85
    case slow = 0.92
    case normal = 1.0
    case quick = 1.1
    case quicker = 1.2

    /// The choice nearest a rate, so a rate outside the choices lands on the nearer end.
    public init(nearest rate: Double) {
        self = Self.allCases.min { abs($0.rawValue - rate) < abs($1.rawValue - rate) } ?? .normal
    }

    public var label: String {
        switch self {
        case .slower: "Slower"
        case .slow: "Slow"
        case .normal: "Normal"
        case .quick: "Quick"
        case .quicker: "Quicker"
        }
    }
}

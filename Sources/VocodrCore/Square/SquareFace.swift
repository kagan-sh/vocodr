import Foundation

public enum SquareFace: Equatable, Sendable, CaseIterable {
    case resting, hearing, thinking, speaking, waiting, muted, alert

    public static let cycle = 12.0

    public init(_ pill: Pill) {
        self =
            switch pill {
            case .idle: .resting
            case .listening, .call(.capturing, _, _): .hearing
            case .working, .call(.thinking, _, _): .thinking
            case .speaking, .call(.speaking, _, _): .speaking
            case .call(.listening, _, _): .waiting
            case .call(.muted, _, _): .muted
            case .sending, .message: .alert
            }
    }

    public var isStill: Bool { self == .resting || self == .muted }

    public func pose(at time: Double) -> SquarePose {
        let turn = 2 * Double.pi * time / Self.cycle
        return switch self {
        case .resting: .rest
        case .hearing: SquarePose([.eye: 1, .nod: -0.15, .tilt: 0.11 + sin(2 * turn) * 0.05, .hover: -2])
        case .thinking: SquarePose([.eye: 1, .nod: -0.6, .turn: 0.4, .tilt: -0.17, .dial: sin(5 * turn)])
        case .speaking: SquarePose([.eye: 1, .tilt: sin(4 * turn) * 0.09, .turn: sin(2 * turn) * 0.35, .hover: -2])
        case .waiting: SquarePose([.eye: 1.28, .nod: -0.1, .tilt: 0.05 + sin(turn) * 0.04, .hover: -1.5])
        case .muted: SquarePose([.eye: 1, .nod: 0.35, .hover: 2, .dial: -1])
        case .alert: SquarePose([.eye: 1, .nod: -0.12, .tilt: 0.08, .dial: 1, .hover: -2 - sin(5 * turn) * 1.5])
        }
    }
}

extension Pill {
    public var needsWords: Bool {
        switch self {
        case .sending, .message, .call(.muted, _, _): true
        case .call(_, let notice, _): notice != nil
        case .idle, .listening, .working, .speaking: false
        }
    }
}

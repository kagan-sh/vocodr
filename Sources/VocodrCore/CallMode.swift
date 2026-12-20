import Foundation

public enum CallPause: Double, Codable, CaseIterable, Identifiable, Sendable {
    case short = 0.8
    case normal = 1.2
    case relaxed = 1.6
    case long = 2.0
    case patient = 2.5

    public var id: Self { self }

    public var label: String {
        String(format: "%.1f s", rawValue)
    }

    public var duration: Duration {
        .milliseconds(Int((rawValue * 1000).rounded()))
    }

    public init(nearest raw: Double) {
        self = Self.allCases.min { abs($0.rawValue - raw) < abs($1.rawValue - raw) } ?? .normal
    }
}

public enum CallPhase: Equatable, Sendable {
    case listening
    case capturing
    case thinking
    case speaking
}

public struct CallTurnDetector: Sendable {
    public static let bargeInFramesRequired = 2

    public enum Event: Equatable, Sendable {
        case bargeIn
        case speechStarted
        case commitTurn
    }

    public private(set) var isCapturing = false
    private var silenceSince: Duration?
    private var bargeInFrames = 0

    public init() {}

    public mutating func step(
        hasSpeech: Bool,
        isAgentSpeaking: Bool,
        at now: Duration,
        pause: Duration
    ) -> Event? {
        if isAgentSpeaking && !isCapturing {
            if hasSpeech {
                bargeInFrames += 1
                if bargeInFrames >= Self.bargeInFramesRequired {
                    bargeInFrames = 0
                    isCapturing = true
                    silenceSince = nil
                    return .bargeIn
                }
            } else {
                bargeInFrames = 0
            }
            return nil
        }

        bargeInFrames = 0
        if !isCapturing {
            guard hasSpeech else { return nil }
            isCapturing = true
            silenceSince = nil
            return .speechStarted
        }

        if hasSpeech {
            silenceSince = nil
            return nil
        }

        if let started = silenceSince {
            if now >= started && now - started >= pause {
                isCapturing = false
                silenceSince = nil
                return .commitTurn
            }
            return nil
        }
        silenceSince = now
        return nil
    }

    public mutating func reset() {
        isCapturing = false
        silenceSince = nil
        bargeInFrames = 0
    }
}

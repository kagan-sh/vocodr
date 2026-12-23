import Foundation

public enum CallPause: Double, Codable, CaseIterable, Identifiable, Sendable {
    case short = 1.2
    case normal = 1.8
    case relaxed = 2.4
    case long = 3.0
    case patient = 3.5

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
    case muted
}

public struct CallMicrophone: Equatable, Sendable {
    public private(set) var isMuted = false
    public private(set) var isOpen = false

    public init() {}

    public mutating func toggleMute() {
        isMuted.toggle()
        isOpen = false
    }

    public mutating func claimOpening() -> Bool {
        guard !isMuted, !isOpen else { return false }
        isOpen = true
        return true
    }
}

public enum CallAudio {
    public static let silenceFloor: Float = 0.002

    public static func hasSignal(_ samples: [Float], floor: Float = silenceFloor) -> Bool {
        guard !samples.isEmpty else { return false }
        var energy: Float = 0
        for sample in samples { energy += sample * sample }
        return energy >= floor * floor * Float(samples.count)
    }
}

public struct CallSecurePause: Sendable {
    public private(set) var isPaused = false

    public init() {}

    public mutating func update(secureInput: Bool) -> Bool {
        defer { isPaused = secureInput }
        return secureInput && !isPaused
    }
}

public struct CallTurnDetector: Sendable {
    public static let bargeInFramesRequired = 3
    public static let postSpeechCooldown: Duration = .milliseconds(600)

    public enum Event: Equatable, Sendable {
        case bargeIn
        case speechStarted
        case commitTurn
    }

    public private(set) var isCapturing = false
    private var silenceSince: Duration?
    private var bargeInFrames = 0
    private var wasAgentSpeaking = false
    private var cooldownUntil: Duration?

    public init() {}

    public func isInEchoCooldown(at now: Duration) -> Bool {
        guard let until = cooldownUntil else { return false }
        return now < until
    }

    public mutating func step(
        hasSpeech: Bool,
        isAgentSpeaking: Bool,
        at now: Duration,
        pause: Duration
    ) -> Event? {
        if isAgentSpeaking {
            wasAgentSpeaking = true
            cooldownUntil = nil
        } else if wasAgentSpeaking {
            wasAgentSpeaking = false
            if !isCapturing {
                cooldownUntil = now + Self.postSpeechCooldown
            }
        }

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
            if isInEchoCooldown(at: now) { return nil }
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
        wasAgentSpeaking = false
        cooldownUntil = nil
    }
}

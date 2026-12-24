import Accelerate

public enum CallPace: String, Codable, CaseIterable, Identifiable, Sendable {
    case quick
    case balanced
    case patient

    public var id: Self { self }

    public var label: String {
        switch self {
        case .quick: "Quick"
        case .balanced: "Balanced"
        case .patient: "Patient"
        }
    }

    public var scale: Double {
        switch self {
        case .quick: 0.75
        case .balanced: 1
        case .patient: 1.6
        }
    }

    public init(saved: Any?) {
        if let raw = saved as? String, let pace = Self(rawValue: raw) {
            self = pace
        } else if let seconds = saved as? Double {
            if seconds < 1.65 {
                self = .quick
            } else if seconds < 2.55 {
                self = .balanced
            } else {
                self = .patient
            }
        } else {
            self = .balanced
        }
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
        vDSP_svesq(samples, 1, &energy, vDSP_Length(samples.count))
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
    static let probeDelay: Duration = .milliseconds(700)
    static let ceiling: Duration = .seconds(8)
    static let mostLearnedPauses = 5

    public enum Event: Equatable, Sendable {
        case bargeIn
        case speechStarted
        case probe
        case commitTurn
    }

    public private(set) var isCapturing = false
    private var learnedPauses = 0
    private var silenceSince: Duration?
    private var isProbed = false
    private var ending: CallEnding?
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
        pace: CallPace,
        isHeld: Bool = false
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
            bargeInFrames = hasSpeech ? bargeInFrames + 1 : 0
            guard bargeInFrames >= Self.bargeInFramesRequired else { return nil }
            bargeInFrames = 0
            isCapturing = true
            return .bargeIn
        }

        bargeInFrames = 0
        if !isCapturing {
            guard hasSpeech, !isInEchoCooldown(at: now) else { return nil }
            isCapturing = true
            return .speechStarted
        }

        if hasSpeech {
            if isProbed { learnedPauses = min(learnedPauses + 1, Self.mostLearnedPauses) }
            endSilence()
            return nil
        }
        if isHeld {
            silenceSince = nil
            return nil
        }
        return stepSilence(at: now, pace: pace)
    }

    public mutating func judge(_ ending: CallEnding) {
        if isProbed { self.ending = ending }
    }

    public mutating func reset() {
        self = Self()
    }

    private mutating func stepSilence(at now: Duration, pace: CallPace) -> Event? {
        guard let started = silenceSince else {
            silenceSince = now
            return nil
        }
        let silence = now - started
        if !isProbed {
            guard silence >= Self.probeDelay else { return nil }
            isProbed = true
            return .probe
        }
        let wait = ending.map { $0.wait(afterPauses: learnedPauses) * pace.scale } ?? Self.ceiling
        guard silence >= min(wait, Self.ceiling) else { return nil }
        isCapturing = false
        endSilence()
        return .commitTurn
    }

    private mutating func endSilence() {
        silenceSince = nil
        isProbed = false
        ending = nil
    }
}

/// The first-run setup's steps, in order.
public enum SetupStep: Int, CaseIterable, Sendable {
    case welcome
    case microphone
    case paste
    case models
    case talkKey
    case tryIt
    case agents

    public var title: String {
        switch self {
        case .welcome: "Welcome"
        case .microphone: "Microphone"
        case .paste: "Paste access"
        case .models: "Models"
        case .talkKey: "Talk key"
        case .tryIt: "Try it"
        case .agents: "Agents"
        }
    }

    public var next: SetupStep? { SetupStep(rawValue: rawValue + 1) }
    public var previous: SetupStep? { SetupStep(rawValue: rawValue - 1) }
    /// A step that checks the Mac; until its check passes, moving on is skipping it.
    public var checksTheMac: Bool { self == .microphone || self == .paste || self == .models }
}

/// What setup reads from the Mac: the two permissions and the models on disk.
public struct SetupState: Equatable, Sendable {
    public enum Access: Equatable, Sendable {
        case notAsked
        case allowed
        case denied
    }

    public var microphone: Access
    public var canPaste: Bool
    public var hasHearing: Bool
    public var hasVoice: Bool

    public init(microphone: Access, canPaste: Bool, hasHearing: Bool, hasVoice: Bool) {
        self.microphone = microphone
        self.canPaste = canPaste
        self.hasHearing = hasHearing
        self.hasVoice = hasVoice
    }

    /// The talk key cannot work without these; a voice is optional.
    public var lacksEssentials: Bool {
        microphone != .allowed || !canPaste || !hasHearing
    }

    /// Setup opens by itself at launch only while an essential is missing and the person has not
    /// finished or dismissed it.
    public func opensAtLaunch(dismissed: Bool) -> Bool {
        !dismissed && lacksEssentials
    }

    /// A step that checks the Mac is done when the check passes; the others once the person passed them.
    public func isDone(_ step: SetupStep, current: SetupStep) -> Bool {
        switch step {
        case .microphone: microphone == .allowed
        case .paste: canPaste
        case .models: hasHearing && hasVoice
        case .welcome, .talkKey, .tryIt, .agents: step.rawValue < current.rawValue
        }
    }

    /// Why a test take cannot run yet: it needs the microphone, a hearing model, and paste access,
    /// since the words are pasted into the setup window.
    public var tryItBlocker: String? {
        if microphone != .allowed { return "Allow the microphone first." }
        if !hasHearing { return "Download a hearing model first." }
        if !canPaste { return "Turn on paste access first: your words are pasted into the box below." }
        return nil
    }

    public static func pastePaneName(macOSMajorVersion: Int) -> String {
        macOSMajorVersion >= 27 ? "Device Control and Data Access" : "Accessibility"
    }
}

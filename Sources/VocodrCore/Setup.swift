import Foundation

/// The tracked items on the setup card, in order. Talk and draw is optional and not counted as ready progress.
public enum SetupItem: Int, CaseIterable, Sendable {
    case microphone
    case paste
    case models
    case cli
    case talkAndDraw

    public var number: String {
        String(format: "%02d", rawValue + 1)
    }

    public var title: String {
        switch self {
        case .microphone: "Microphone"
        case .paste: "Paste into apps"
        case .models: "Voice & Speech models"
        case .cli: "Agent command line"
        case .talkAndDraw: "Talk and draw"
        }
    }

    public var isOptional: Bool { self == .talkAndDraw }
}

public enum TalkAndDrawSetup: Equatable, Sendable {
    case off
    case needsScreenRecording
    case ready
}

/// Live progress for the active model or runtime download shown on row 03.
public struct SetupModelsProgress: Equatable, Sendable {
    public let label: String
    public let fraction: Double
    public let timeLeft: Duration?

    public init(label: String, fraction: Double, timeLeft: Duration? = nil) {
        self.label = label
        self.fraction = fraction
        self.timeLeft = timeLeft
    }

    public var clampedFraction: Double { min(max(fraction, 0), 1) }
    public var percent: Int { Int((clampedFraction * 100).rounded()) }

    public var detailText: String {
        if let timeLeft, timeLeft >= .seconds(1) {
            let eta = timeLeft.formatted(.units(width: .abbreviated, maximumUnitCount: 1))
            return "\(label) · \(percent)% · \(eta) left"
        }
        return "\(label) · \(percent)%"
    }
}

/// What setup reads from the Mac: permissions, models on disk, and the CLI symlink.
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
    public var hasCLI: Bool
    public var talkAndDraw: TalkAndDrawSetup

    public init(
        microphone: Access,
        canPaste: Bool,
        hasHearing: Bool,
        hasVoice: Bool,
        hasCLI: Bool = false,
        talkAndDraw: TalkAndDrawSetup = .off
    ) {
        self.microphone = microphone
        self.canPaste = canPaste
        self.hasHearing = hasHearing
        self.hasVoice = hasVoice
        self.hasCLI = hasCLI
        self.talkAndDraw = talkAndDraw
    }

    /// The talk key cannot work without these; a voice, the CLI and talk and draw are optional.
    public var lacksEssentials: Bool {
        microphone != .allowed || !canPaste || !hasHearing
    }

    /// Setup opens at launch only while an essential is missing and setup was not dismissed.
    public func opensAtLaunch(dismissed: Bool) -> Bool {
        !dismissed && lacksEssentials
    }

    public func isReady(_ item: SetupItem) -> Bool {
        switch item {
        case .microphone: microphone == .allowed
        case .paste: canPaste
        case .models: hasHearing && hasVoice
        case .cli: hasCLI
        case .talkAndDraw: talkAndDraw == .ready
        }
    }

    public var readyCount: Int {
        SetupItem.allCases.filter { !$0.isOptional && isReady($0) }.count
    }
    public var totalCount: Int { SetupItem.allCases.filter { !$0.isOptional }.count }
    public var isAllReady: Bool { readyCount == totalCount }
    public var progressLabel: String { "\(readyCount) / \(totalCount) READY" }

    public static func pastePaneName(macOSMajorVersion: Int) -> String {
        macOSMajorVersion >= 27 ? "Device Control and Data Access" : "Accessibility"
    }
}

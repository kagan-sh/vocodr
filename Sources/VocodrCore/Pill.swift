public enum OutputMode: Equatable, Sendable {
    case text
    case dub

    public var toggled: OutputMode {
        self == .text ? .dub : .text
    }
}

/// What the pill at the bottom of the screen shows. Listening wins over a voice notice, which wins over
/// speaking: the voice is held while the microphone records, so it is not speaking to the person then.
public enum Pill: Equatable, Sendable {
    case idle
    case listening(OutputMode)
    case working(OutputMode)
    case speaking(SpeakingState)
    case call(CallPhase, notice: String? = nil, lock: LockName? = nil, speaking: SpeakingState? = nil)
    case sending(Int)
    case message(String)

    public init(
        status: Status,
        isSpeaking: Bool,
        speaking: SpeakingState? = nil,
        callPhase: CallPhase? = nil,
        callLock: LockName? = nil,
        voiceNotice: String?,
        outputMode: OutputMode = .text
    ) {
        if let callPhase {
            let notice: String? = if case .notice(let message) = status { message } else { nil }
            self = .call(
                callPhase, notice: notice, lock: callLock,
                speaking: callPhase == .speaking ? speaking : nil)
            return
        }
        switch status {
        case .starting, .recording: self = .listening(outputMode)
        case .transcribing: self = .working(outputMode)
        case .sending(let left): self = .sending(left)
        case .notice(let message): self = .message(message)
        case .loading, .ready, .failed:
            self = voiceNotice.map { .message($0) } ?? (isSpeaking ? .speaking(speaking ?? SpeakingState()) : .idle)
        }
    }

    /// Esc is taken from other apps only while the pill offers it; while listening, with the talk key's modifiers too.
    public func escapeModifiers(talk: Shortcut) -> Set<ShortcutModifiers> {
        switch self {
        case .listening: [[], talk.modifiers]
        case .speaking, .sending, .call: [[]]
        case .idle, .working, .message: []
        }
    }

    public func tabModifiers(talk: Shortcut) -> Set<ShortcutModifiers> {
        switch self {
        case .listening: talk.modifiers.contains(.command) ? [[]] : [[], talk.modifiers]
        case .idle, .working, .speaking, .sending, .message, .call: []
        }
    }

    /// What VoiceOver says when the pill changes; nil when it goes away.
    public var announcement: String? {
        switch self {
        case .idle: nil
        case .listening(.text): "Listening"
        case .listening(.dub): "Listening, Dub mode"
        case .working(.text): "Transcribing"
        case .working(.dub): "Dubbing"
        case .speaking(let state):
            Self.speakingAnnouncement(state)
        case .call(let phase, let notice, let lock, let speaking):
            [Self.callAnnouncement(phase, speaking: speaking), lock.map(Self.lockAnnouncement), notice]
                .compactMap(\.self).joined(separator: " ")
        case .sending(let left): left == SendCountdown.seconds ? label : "\(left)"
        case .message(let message): message
        }
    }

    public var label: String? {
        if case .sending(let left) = self { "Sending in \(left). Press Escape to stop." } else { announcement }
    }

    public static func callSpeechAnnouncement(from previous: Pill, to next: Pill) -> String? {
        guard case .call(let oldPhase, _, _, let oldSpeaking) = previous,
            case .call(let nextPhase, _, _, let nextSpeaking) = next, nextPhase == .speaking
        else { return nil }
        if oldPhase == .speaking,
            (oldSpeaking?.speaker ?? SpeakerIdentity()) == (nextSpeaking?.speaker ?? SpeakerIdentity())
        {
            return nil
        }
        return callAnnouncement(.speaking, speaking: nextSpeaking)
    }

    private static func callAnnouncement(_ phase: CallPhase, speaking: SpeakingState? = nil) -> String {
        switch phase {
        case .listening: return "Call mode active. Listening. Press Escape to end."
        case .capturing: return "Call mode, hearing you."
        case .thinking: return "Call mode, sending."
        case .speaking:
            let subject = speaking?.speaker.from.map { "\($0) speaking" } ?? "speaking"
            return "Call mode, \(subject). Speak to interrupt, or press Escape to end."
        case .muted: return "Call mode, microphone muted. Press Escape to end."
        }
    }

    public static func muteAnnouncement(from previous: CallPhase, to next: CallPhase) -> String? {
        guard (previous == .muted) != (next == .muted) else { return nil }
        return next == .muted ? "Microphone muted" : "Microphone on"
    }

    public static func lockAnnouncement(_ lock: LockName?) -> String {
        lock.map { "Locked to \($0.spoken)." } ?? "Unlocked. Following focus."
    }

    private static func speakingAnnouncement(_ state: SpeakingState) -> String {
        let subject = state.speaker.from.map { "Speaking from \($0)" } ?? "Speaking"
        if state.queued > 0 {
            return "\(subject), \(state.queued) waiting. Press Escape to skip, double Escape to stop all."
        }
        return "\(subject). Press Escape to stop."
    }
}

public struct PillShortcuts: Equatable, Sendable {
    public let escapes: Set<ShortcutModifiers>
    public let tabs: Set<ShortcutModifiers>
    public let offersMute: Bool
    public let offersUndo: Bool

    public init(pill: Pill, talk: Shortcut, annotation: AnnotationStatus = AnnotationStatus()) {
        escapes = pill.escapeModifiers(talk: talk)
        tabs = pill.tabModifiers(talk: talk)
        offersMute = if case .call = pill { true } else { false }
        offersUndo = annotation.isDrawing && annotation.photoCount > 0
    }
}

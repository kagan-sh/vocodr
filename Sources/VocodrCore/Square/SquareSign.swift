public struct SquareSign: Equatable, Sendable {
    public enum Tint: Equatable, Sendable {
        case ember, amber, green, coral
        case speaker(HexColor)
    }

    private static let longestWords = 27

    public let title: String
    public let detail: String?
    public let tint: Tint

    public static func speakerColor(for pill: Pill) -> HexColor? {
        switch pill {
        case .speaking(let state): Self.speakerColor(for: state)
        case .call(.speaking, _, _, let speaking): speaking.flatMap(Self.speakerColor(for:))
        default: nil
        }
    }

    private static func speakerColor(for state: SpeakingState) -> HexColor? {
        guard state.speaker.from != nil else { return nil }
        return state.speaker.resolvedColor?.liftedForDarkSurface
    }

    public init?(
        _ pill: Pill, words: String = "", annotation: AnnotationStatus = AnnotationStatus(),
        talkAndDraw: Bool = false
    ) {
        var title: String
        var detail: String?
        var tint: Tint
        let escape = annotation.isDrawing ? AnnotationText.escape(sends: Self.isHearingCall(pill)) : nil
        switch pill {
        case .idle: return nil
        case .listening(let mode):
            title = mode == .dub ? "Listening · dub" : "Listening"
            detail =
                words.isEmpty
                ? (mode == .text ? "tab dubs · " : "") + (escape ?? "esc cancels")
                : words.count > Self.longestWords ? "…" + words.suffix(Self.longestWords) : words
            if words.isEmpty, mode == .text, talkAndDraw, !annotation.isDrawing {
                detail = "\(detail ?? "") · \(AnnotationText.drawHint)"
            }
            tint = .ember
        case .working(let mode):
            title = mode == .dub ? "Dubbing" : "Transcribing"
            detail = nil
            tint = .ember
        case .speaking(let state):
            title = state.speaker.from ?? "Speaking"
            detail = state.queued > 0 ? "+\(state.queued) waiting · esc skips" : "speaking · esc stops"
            tint = Self.speakerColor(for: pill).map(Tint.speaker) ?? .amber
        case .call(let phase, let notice, let lock, let speaking):
            detail = notice ?? lock.map { "in \($0.app) · \(escape ?? "esc ends")" } ?? escape ?? "esc ends the call"
            if phase == .speaking, let name = speaking?.speaker.from {
                title = name
                tint = Self.speakerColor(for: pill).map(Tint.speaker) ?? .green
            } else {
                title = "Call · \(Self.words(for: phase))"
                tint = phase == .muted ? .coral : .green
            }
        case .sending(let left):
            title = "Sending in \(left)"
            detail = "esc stops"
            tint = .amber
        case .message(let message):
            title = message
            detail = nil
            tint = .coral
        }
        if let summary = annotation.summary {
            detail = detail.map { "\($0) · \(summary)" } ?? summary
        }
        self.title = title
        self.detail = detail
        self.tint = tint
    }

    private static func isHearingCall(_ pill: Pill) -> Bool {
        if case .call(.capturing, _, _, _) = pill { true } else { false }
    }

    private static func words(for phase: CallPhase) -> String {
        switch phase {
        case .listening: "listening"
        case .capturing: "hearing you"
        case .thinking: "sending"
        case .speaking: "speaking"
        case .muted: "mic off"
        }
    }
}

public struct SquarePatience: Sendable {
    public static let idle = 8.0
    public static let answer = 150.0

    private var answerDue = 0.0

    public init() {}

    public mutating func wait(after pill: Pill, at now: Double) -> Double {
        switch pill {
        case .working, .sending: answerDue = now + Self.answer
        case .speaking, .call: answerDue = 0
        case .idle, .listening, .message: break
        }
        return max(Self.idle, answerDue - now)
    }
}

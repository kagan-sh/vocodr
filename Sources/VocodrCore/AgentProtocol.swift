import Foundation

/// One request per connection from the `vocodr` CLI to the app, as one JSON line.
public enum Request: Codable, Equatable, Sendable {
    case say(text: String, tone: Tone, from: String? = nil, color: HexColor? = nil, voice: String? = nil)
    case export(text: String, tone: Tone, path: String)
    case stop
    case status
    case dictList
    case dictAdd(aliases: [String], replacement: String)
    case dictRemove(term: String)

    public var timeoutSeconds: Int {
        switch self {
        case .export: 60
        case .say, .stop, .status, .dictList, .dictAdd, .dictRemove: 5
        }
    }

    /// A `say` of the text without its outer blank space; nil when nothing is left to say.
    public static func say(
        _ text: String,
        tone: Tone,
        from: String? = nil,
        color: HexColor? = nil,
        voice: String? = nil
    ) -> Request? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let cleanFrom = from?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanVoice = voice?.trimmingCharacters(in: .whitespacesAndNewlines)
        return .say(
            text: trimmed,
            tone: tone,
            from: cleanFrom?.isEmpty == true ? nil : cleanFrom,
            color: color,
            voice: cleanVoice?.isEmpty == true ? nil : cleanVoice
        )
    }

    public static func export(_ text: String, tone: Tone, to path: String) -> Request? {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedText.isEmpty, !trimmedPath.isEmpty else { return nil }
        return .export(text: trimmedText, tone: tone, path: trimmedPath)
    }
}

public enum Tone: String, Codable, CaseIterable, Sendable {
    case normal
    case serious
    case thinking
    case happy
}

public enum Response: Codable, Equatable, Sendable {
    case done
    case notice(String)
    case exported(String)
    case status(VoiceStatus)
    case dictionary([DictionaryEntry])
    case refused(String)
}

public struct VoiceStatus: Codable, Equatable, Sendable {
    public var state: VoiceState
    public var voice: String
    public var queued: Int

    public init(state: VoiceState, voice: String, queued: Int) {
        self.state = state
        self.voice = voice
        self.queued = queued
    }
}

public enum VoiceState: String, Codable, Sendable {
    case loading
    case ready
    case speaking
    case listening
    case failed
}

public enum AppPaths {
    /// `VOCODR_DATA_DIR` moves the socket and the models, so a test app can run beside the installed one.
    public static let support =
        ProcessInfo.processInfo.environment["VOCODR_DATA_DIR"].map { URL(filePath: $0, directoryHint: .isDirectory) }
        ?? URL.applicationSupportDirectory.appending(path: "Vocodr", directoryHint: .isDirectory)
    public static let socket = support.appending(path: "vocodr.sock").path(percentEncoded: false)
    public static let models = support.appending(path: "models", directoryHint: .isDirectory)
    public static let photos: URL = {
        if let root = ProcessInfo.processInfo.environment["VOCODR_DATA_DIR"] {
            return URL(filePath: root, directoryHint: .isDirectory)
                .appending(path: "photos", directoryHint: .isDirectory)
        }
        return URL.cachesDirectory
            .appending(path: "sh.kagan.vocodr", directoryHint: .isDirectory)
            .appending(path: "photos", directoryHint: .isDirectory)
    }()
}

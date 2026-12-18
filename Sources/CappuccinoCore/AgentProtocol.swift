import Foundation

/// One request per connection from the `cappuccino` CLI to the app, as one JSON line.
public enum Request: Codable, Equatable, Sendable {
    case say(text: String)
    case stop
    case status

    /// A `say` of the text without its outer blank space; nil when nothing is left to say.
    public static func say(_ text: String) -> Request? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : .say(text: trimmed)
    }
}

public enum Response: Codable, Equatable, Sendable {
    case done
    case status(VoiceStatus)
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
    public static let support = URL.applicationSupportDirectory.appending(path: "Cappuccino", directoryHint: .isDirectory)
    public static let socket = support.appending(path: "cappuccino.sock").path(percentEncoded: false)
    public static let models = support.appending(path: "models", directoryHint: .isDirectory)
}

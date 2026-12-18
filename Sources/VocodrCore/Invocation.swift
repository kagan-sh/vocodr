import Foundation

public enum HelpTopic: Sendable {
    case root
    case skill
    case say
    case stop
    case status
}

public enum Invocation: Equatable, Sendable {
    case help(HelpTopic)
    case skill
    case request(Request)

    /// `arguments` excludes the program name. `standardInput` returns nil when stdin is a terminal.
    public static func parse(_ arguments: [String], standardInput: () -> String?) throws(UsageError) -> Invocation {
        guard let command = arguments.first else { return .help(.root) }
        let rest = Array(arguments.dropFirst())
        let asksHelp = rest == ["--help"] || rest == ["-h"]
        switch command {
        case "--help", "-h", "help":
            return .help(.root)
        case "skill":
            if asksHelp { return .help(.skill) }
            guard rest.isEmpty else { throw UsageError("skill takes no arguments. Run `vocodr skill --help`.") }
            return .skill
        case "say":
            if asksHelp { return .help(.say) }
            var words = rest
            var tone = Tone.normal
            if let flag = words.firstIndex(of: "--tone") {
                let choices = Tone.allCases.map(\.rawValue).joined(separator: ", ")
                guard flag + 1 < words.count, let picked = Tone(rawValue: words[flag + 1]) else {
                    throw UsageError("--tone takes one of: \(choices).")
                }
                tone = picked
                words.removeSubrange(flag...(flag + 1))
            }
            let text = words.isEmpty ? standardInput() ?? "" : words.joined(separator: " ")
            guard let say = Request.say(text, tone: tone) else {
                throw UsageError("nothing to say. Example: vocodr say \"Done. All tests pass.\"")
            }
            return .request(say)
        case "stop", "status":
            let topic: HelpTopic = command == "stop" ? .stop : .status
            if asksHelp { return .help(topic) }
            guard rest.isEmpty else {
                throw UsageError("\(command) takes no arguments. Run `vocodr \(command) --help`.")
            }
            return .request(command == "stop" ? .stop : .status)
        default:
            throw UsageError("unknown command '\(command)'. Run `vocodr --help`.")
        }
    }
}

public struct UsageError: Error, Equatable {
    public let message: String

    init(_ message: String) {
        self.message = message
    }
}

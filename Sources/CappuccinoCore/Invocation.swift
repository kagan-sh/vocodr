import Foundation


public enum HelpTopic: Sendable {
    case root
    case say
    case stop
    case status
}

public enum Invocation: Equatable, Sendable {
    case help(HelpTopic)
    case request(Request)

    /// `arguments` excludes the program name. `standardInput` returns nil when stdin is a terminal.
    public static func parse(_ arguments: [String], standardInput: () -> String?) throws(UsageError) -> Invocation {
        guard let command = arguments.first else { return .help(.root) }
        let rest = Array(arguments.dropFirst())
        let asksHelp = rest == ["--help"] || rest == ["-h"]
        switch command {
        case "--help", "-h", "help":
            return .help(.root)
        case "say":
            if asksHelp { return .help(.say) }
            let text = (rest.isEmpty ? standardInput() ?? "" : rest.joined(separator: " "))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { throw UsageError("nothing to say. Example: cappuccino say \"Done. All tests pass.\"") }
            return .request(.say(text: text))
        case "stop", "status":
            let topic: HelpTopic = command == "stop" ? .stop : .status
            if asksHelp { return .help(topic) }
            guard rest.isEmpty else { throw UsageError("\(command) takes no arguments. Run `cappuccino \(command) --help`.") }
            return .request(command == "stop" ? .stop : .status)
        default:
            throw UsageError("unknown command '\(command)'. Run `cappuccino --help`.")
        }
    }
}

public struct UsageError: Error, Equatable {
    public let message: String

    init(_ message: String) {
        self.message = message
    }
}

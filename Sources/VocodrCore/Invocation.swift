import Foundation

public enum HelpTopic: Sendable {
    case root
    case skill
    case say
    case export
    case stop
    case status
}

public enum Invocation: Equatable, Sendable {
    case help(HelpTopic)
    case skill
    case request(Request)

    /// `arguments` excludes the program name. `standardInput` returns nil when stdin is a terminal.
    public static func parse(
        _ arguments: [String],
        currentDirectory: String = FileManager.default.currentDirectoryPath,
        standardInput: () -> String?
    ) throws(UsageError) -> Invocation {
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
            let tone = try extractTone(from: &words)
            let text = words.isEmpty ? standardInput() ?? "" : words.joined(separator: " ")
            guard let say = Request.say(text, tone: tone) else {
                throw UsageError("nothing to say. Example: vocodr say \"Done. All tests pass.\"")
            }
            return .request(say)
        case "export":
            if asksHelp { return .help(.export) }
            let parsed = try parseExport(rest, currentDirectory: currentDirectory)
            let text = parsed.words.isEmpty ? standardInput() ?? "" : parsed.words.joined(separator: " ")
            guard let request = Request.export(text, tone: parsed.tone, to: parsed.path) else {
                throw UsageError("nothing to export. Example: vocodr export --out reply.m4a \"All set.\"")
            }
            return .request(request)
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

    private static func extractTone(from words: inout [String]) throws(UsageError) -> Tone {
        guard let flag = words.firstIndex(of: "--tone") else { return .normal }
        let choices = Tone.allCases.map(\.rawValue).joined(separator: ", ")
        guard flag + 1 < words.count, let picked = Tone(rawValue: words[flag + 1]) else {
            throw UsageError("--tone takes one of: \(choices).")
        }
        words.removeSubrange(flag...(flag + 1))
        return picked
    }

    private static func parseExport(_ arguments: [String], currentDirectory: String)
        throws(UsageError) -> (tone: Tone, path: String, words: [String])
    {
        var tone: Tone?
        var rawPath: String?
        var words: [String] = []
        var index = 0
        var literal = false
        let choices = Tone.allCases.map(\.rawValue).joined(separator: ", ")
        while index < arguments.count {
            let arg = arguments[index]
            if literal {
                words.append(arg)
                index += 1
                continue
            }
            if arg == "--" {
                literal = true
                index += 1
            } else if arg == "--tone" {
                guard tone == nil else { throw UsageError("--tone may only be given once.") }
                guard index + 1 < arguments.count, let picked = Tone(rawValue: arguments[index + 1]) else {
                    throw UsageError("--tone takes one of: \(choices).")
                }
                tone = picked
                index += 2
            } else if arg == "--out" || arg == "-o" {
                guard rawPath == nil else { throw UsageError("\(arg) may only be given once.") }
                guard index + 1 < arguments.count else {
                    throw UsageError("\(arg) requires a destination file path.")
                }
                let trimmed = arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    throw UsageError("\(arg) requires a non-empty file path.")
                }
                rawPath = trimmed
                index += 2
            } else {
                words.append(arg)
                index += 1
            }
        }
        guard let rawPath else {
            throw UsageError("export needs --out <path>. Example: vocodr export --out reply.m4a \"All set.\"")
        }
        guard ExportFormat.from(path: rawPath) != nil else {
            throw UsageError("unsupported audio format. Use \(ExportFormat.supportedList).")
        }
        let base = URL(filePath: currentDirectory, directoryHint: .isDirectory)
        let resolved = URL(filePath: rawPath, relativeTo: base).standardizedFileURL.path(percentEncoded: false)
        return (tone ?? .normal, resolved, words)
    }
}

public struct UsageError: Error, Equatable {
    public let message: String

    init(_ message: String) {
        self.message = message
    }
}

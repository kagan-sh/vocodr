import Foundation

public enum HelpTopic: Sendable {
    case root
    case skill
    case say
    case export
    case stop
    case status
    case dict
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
            let parsed = try parseSay(rest)
            let text = parsed.words.isEmpty ? standardInput() ?? "" : parsed.words.joined(separator: " ")
            guard
                let say = Request.say(
                    text, tone: parsed.tone, from: parsed.from, color: parsed.color, voice: parsed.voice)
            else {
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
        case "dict":
            if rest.isEmpty || asksHelp { return .help(.dict) }
            return try parseDict(rest)
        default:
            throw UsageError("unknown command '\(command)'. Run `vocodr --help`.")
        }
    }

    private static func readNonEmptyOption(
        _ flag: String, from arguments: [String], at index: inout Int, label: String, current: String?
    ) throws(UsageError) -> String {
        guard current == nil else { throw UsageError("\(flag) may only be given once.") }
        guard index + 1 < arguments.count else { throw UsageError("\(flag) requires \(label).") }
        let trimmed = arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw UsageError("\(flag) requires a non-empty \(label).") }
        index += 2
        return trimmed
    }

    private static func readTone(from arguments: [String], at index: inout Int, current: Tone?) throws(UsageError)
        -> Tone
    {
        guard current == nil else { throw UsageError("--tone may only be given once.") }
        let choices = Tone.allCases.map(\.rawValue).joined(separator: ", ")
        guard index + 1 < arguments.count, let picked = Tone(rawValue: arguments[index + 1]) else {
            throw UsageError("--tone takes one of: \(choices).")
        }
        index += 2
        return picked
    }

    private static func scanWords(
        _ arguments: [String],
        handleFlag: (String, inout Int) throws(UsageError) -> Bool
    ) throws(UsageError) -> [String] {
        var words: [String] = []
        var index = 0
        while index < arguments.count {
            let arg = arguments[index]
            if arg == "--" {
                words.append(contentsOf: arguments[(index + 1)...])
                break
            }
            if try handleFlag(arg, &index) { continue }
            words.append(arg)
            index += 1
        }
        return words
    }

    private static func parseSay(_ arguments: [String]) throws(UsageError) -> (
        tone: Tone, from: String?, color: HexColor?, voice: String?, words: [String]
    ) {
        var tone: Tone?
        var from: String?
        var color: HexColor?
        var voice: String?
        let words = try scanWords(arguments) { arg, index throws(UsageError) in
            switch arg {
            case "--tone":
                tone = try readTone(from: arguments, at: &index, current: tone)
                return true
            case "--from":
                from = try readNonEmptyOption(arg, from: arguments, at: &index, label: "speaker name", current: from)
                return true
            case "--color":
                guard color == nil else { throw UsageError("--color may only be given once.") }
                guard index + 1 < arguments.count, let parsed = HexColor(parsing: arguments[index + 1]) else {
                    throw UsageError("--color takes a 6-digit hex color, e.g. #E57D3E.")
                }
                color = parsed
                index += 2
                return true
            case "--voice":
                voice = try readNonEmptyOption(arg, from: arguments, at: &index, label: "voice id", current: voice)
                return true
            default:
                return false
            }
        }
        return (tone ?? .normal, from, color, voice, words)
    }

    private static func parseExport(_ arguments: [String], currentDirectory: String)
        throws(UsageError) -> (tone: Tone, path: String, words: [String])
    {
        var tone: Tone?
        var rawPath: String?
        let words = try scanWords(arguments) { arg, index throws(UsageError) in
            if arg == "--tone" {
                tone = try readTone(from: arguments, at: &index, current: tone)
                return true
            }
            if arg == "--out" || arg == "-o" {
                rawPath = try readNonEmptyOption(
                    arg, from: arguments, at: &index, label: "destination file path", current: rawPath)
                return true
            }
            return false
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

    private static func parseDict(_ arguments: [String]) throws(UsageError) -> Invocation {
        let subcommand = arguments[0]
        let rest = Array(arguments.dropFirst())
        if rest == ["--help"] || rest == ["-h"] { return .help(.dict) }
        switch subcommand {
        case "list":
            guard rest.isEmpty else { throw UsageError("dict list takes no arguments. Run `vocodr dict --help`.") }
            return .request(.dictList)
        case "add":
            guard rest.count == 2 else {
                throw UsageError(
                    "dict add takes <from> <to>. Quote multi-word terms, e.g. vocodr dict add \"vocoder, vocal\" \"Vocodr\"."
                )
            }
            let aliases = CustomDictionary.parseAliases(rest[0])
            let replacement = rest[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !aliases.isEmpty else { throw UsageError(DictionaryError.emptyAliases.message) }
            guard !replacement.isEmpty else { throw UsageError(DictionaryError.emptyReplacement.message) }
            return .request(.dictAdd(aliases: aliases, replacement: replacement))
        case "remove":
            guard rest.count == 1 else {
                throw UsageError("dict remove takes one term. Example: vocodr dict remove Vocodr")
            }
            let term = rest[0].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty else { throw UsageError("dict remove requires a non-empty term.") }
            return .request(.dictRemove(term: term))
        default:
            throw UsageError("unknown dict subcommand '\(subcommand)'. Use list, add or remove.")
        }
    }
}

public struct UsageError: Error, Equatable {
    public let message: String

    init(_ message: String) {
        self.message = message
    }
}

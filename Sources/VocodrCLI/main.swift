import Foundation
import VocodrCore

signal(SIGPIPE, SIG_IGN)

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write(Data("vocodr: \(message)\n".utf8))
    exit(code)
}

let invocation: Invocation
do {
    invocation = try Invocation.parse(Array(CommandLine.arguments.dropFirst())) {
        isatty(STDIN_FILENO) == 1
            ? nil : String(decoding: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self)
    }
} catch {
    fail(error.message, code: 2)
}

switch invocation {
case .help(let topic):
    print(Help.text(for: topic))
case .skill:
    print(VoiceSkill.text)
case .request(let request):
    switch AppConnection.send(request) {
    case .done:
        break
    case .notice(let message):
        FileHandle.standardError.write(Data("vocodr: \(message)\n".utf8))
    case .exported(let path):
        print(path)
    case .status(let status):
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        print(String(decoding: try encoder.encode(status), as: UTF8.self))
    case .dictionary(let entries):
        for entry in entries {
            print("\(entry.aliases.joined(separator: ", ")) -> \(entry.replacement)")
        }
    case .refused(let reason):
        fail(reason, code: 1)
    }
}

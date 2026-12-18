import AppKit
import CappuccinoCore

/// `Cappuccino --rehearse <takes>`: runs takes through dictation without a key or a paste, then
/// quits. Each take holds the talk key for a second. The "dictation" and "pill" log categories have
/// the times; this is how the start of a take is measured.
@MainActor
enum Rehearsal {
    static let takes: Int? = {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--rehearse"), index + 1 < arguments.count else { return nil }
        return Int(arguments[index + 1])
    }()

    static func run(_ takes: Int, with dictation: Dictation) async {
        await until { dictation.status == .ready }
        try? await Task.sleep(for: .seconds(2))
        for _ in 1...takes {
            dictation.handle(.press, at: .eventNow)
            await until { dictation.status != .starting }
            try? await Task.sleep(for: .seconds(1))
            dictation.handle(.release, at: .eventNow)
            await until { !dictation.status.isListening && dictation.status != .transcribing }
            try? await Task.sleep(for: .seconds(1))
        }
        NSApp.terminate(nil)
    }

    private static func until(_ condition: () -> Bool) async {
        while !condition() {
            try? await Task.sleep(for: .milliseconds(2))
        }
    }
}

import Foundation

public enum PasteText {
    public static let voiceLine =
        "(Voice mode: I'm listening, not reading. Run `cappuccino skill` once if you haven't, then speak "
        + "your answer with `cappuccino say`. A few short, plain sentences.)"

    public static func compose(_ transcript: String) -> String? {
        let words = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? nil : "\(words) \(voiceLine)"
    }
}

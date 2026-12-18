import Foundation

public enum PasteText {
    public static let voiceLine =
        "(Voice mode, this message only: I'm listening, not reading, so speak a short plain answer "
        + "with `vocodr say`, outcome first. Run `vocodr skill` once for the rules.)"

    public static func compose(_ transcript: String, addingVoiceLine: Bool) -> String? {
        let words = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return nil }
        return addingVoiceLine ? "\(words) \(voiceLine)" : words
    }
}

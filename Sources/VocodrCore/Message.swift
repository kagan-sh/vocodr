import Foundation

public enum PastePiece: Equatable, Sendable {
    case file(URL)
    case text(String)
}

public enum PasteTiming {
    public static let betweenPastes: Duration = .milliseconds(300)
    public static let beforeReturn: Duration = .milliseconds(500)
    public static let textOnlyBeforeReturn: Duration = .milliseconds(80)

    public static func waitBeforeReturn(for message: Message) -> Duration {
        message.photos.isEmpty ? textOnlyBeforeReturn : beforeReturn
    }
}

extension Message {
    public func pieces(addingVoiceLine: Bool) -> [PastePiece] {
        let files = photos.map(PastePiece.file)
        guard let words = PasteText.compose(text, addingVoiceLine: addingVoiceLine) else { return files }
        return files + [.text(words)]
    }

    public func threadText(addingVoiceLine: Bool) -> String? {
        var parts: [String] = []
        if let words = PasteText.compose(text, addingVoiceLine: addingVoiceLine) {
            parts.append(words)
        }
        for (photo, number) in zip(photos, numbers) {
            parts.append("[\(number)] \(photo.path(percentEncoded: false))")
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }
}

extension Transcript {
    public func callMessage(
        marks: [Mark], first: Int, dictionary: CustomDictionary = CustomDictionary()
    ) -> Message? {
        let relative = marks.map { Mark(sample: $0.sample - first, photo: $0.photo, number: $0.number) }
        let composed = message(marks: relative, dictionary: dictionary)
        return composed.text.isEmpty ? nil : composed
    }
}

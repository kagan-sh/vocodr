import AppKit
import CappuccinoCore

/// One line for the menu header: what Cappuccino is doing now, with a colored dot.
struct StatusLine: Equatable {
    enum Tint {
        case ready
        case listening
        case speaking
        case waiting
        case failed
    }

    let text: String
    let tint: Tint

    /// `notice` says why another voice than the pick speaks.
    init(dictation: Status, voice: Voice.Phase, notice: String?, isSpeaking: Bool) {
        switch (dictation, voice) {
        case (.failed(let message), _): (text, tint) = (message, .failed)
        case (.starting, _), (.recording, _), (.transcribing, _): (text, tint) = (dictation.text, .listening)
        case (.notice(let message), _): (text, tint) = (message, .waiting)
        case (_, .failed(let reason)): (text, tint) = ("Voice: \(reason)", .failed)
        case (.loading, _): (text, tint) = (dictation.text, .waiting)
        case (_, .loading): (text, tint) = ("Voice: loading…", .waiting)
        case (.ready, .ready) where isSpeaking: (text, tint) = ("Speaking", .speaking)
        case (.ready, .ready): (text, tint) = notice.map { ($0, .waiting) } ?? ("Ready · voice loaded", .ready)
        }
    }

    var dot: NSImage {
        let color: NSColor = switch tint {
        case .ready: .systemGreen
        case .listening: .systemOrange
        case .speaking: .systemBlue
        case .waiting: .systemYellow
        case .failed: .systemRed
        }
        return NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 1, dy: 1)).fill()
            return true
        }
    }
}

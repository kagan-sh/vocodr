import VocodrCore

/// Makes the audio for one voice, line by line. It reports what it makes as `HelperEvent`s, so the
/// speech queue works the same for every engine.
@MainActor
protocol SpeechEngine: AnyObject {
    var sampleRate: Double { get }
    func start(onEvent: @escaping @MainActor (HelperEvent) -> Void, onExit: @escaping @MainActor (String) -> Void)
    func make(line: Int, text: String, steps: Int, tone: Tone, speaker: String?)
    func cancel(through line: Int)
    func shutDown()
}

extension SpeechEngine {
    func make(line: Int, text: String, steps: Int, tone: Tone) {
        make(line: line, text: text, steps: steps, tone: tone, speaker: nil)
    }
}

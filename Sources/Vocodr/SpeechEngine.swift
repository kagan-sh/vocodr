import VocodrCore

/// Makes the audio for one voice, line by line. It reports what it makes as `HelperEvent`s, so the
/// speech queue works the same for every engine.
@MainActor
protocol SpeechEngine: AnyObject {
    var sampleRate: Double { get }
    func start(onEvent: @escaping @MainActor (HelperEvent) -> Void, onExit: @escaping @MainActor (String) -> Void)
    func make(line: Int, text: String, steps: Int, tone: Tone)
    func cancel(through line: Int)
    func shutDown()
}

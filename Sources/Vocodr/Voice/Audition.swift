import CoreAudio
import VocodrCore

/// A sample of a voice that is not the one speaking, on its own engine and player, so the voice that
/// speaks for agents and its queue are not touched. It ends itself when the sample has played.
@MainActor
final class Audition {
    let entry: CatalogEntry
    private let engine: any SpeechEngine
    private let player = SpeechPlayer()
    private let onEnd: @MainActor () -> Void
    private var unplayed = 0
    private let steps: Int
    private var made = false

    init(
        of entry: CatalogEntry, in catalog: Catalog, steps: Int, pace: Pace, on speaker: AudioDeviceID?,
        onEnd: @escaping @MainActor () -> Void
    ) {
        self.entry = entry
        self.steps = steps
        self.onEnd = onEnd
        engine = Voice.engine(for: entry, in: catalog)
        player.use(sampleRate: engine.sampleRate)
        player.use(pace: pace.rawValue)
        if let speaker { player.route(to: speaker) }
        engine.start(
            onEvent: { [weak self] event in self?.handle(event) },
            onExit: { [weak self] _ in self?.end() }
        )
    }

    func end() {
        engine.shutDown()
        player.close()
        onEnd()
    }

    private func handle(_ event: HelperEvent) {
        switch event {
        case .ready:
            engine.make(line: 1, text: SpokenText.from(Voice.sample), steps: steps, tone: .normal)
        case .audio(_, let samples):
            unplayed += 1
            player.play(samples) { [weak self] in
                Task { @MainActor in self?.played() }
            }
        case .finished, .failed:
            made = true
            endWhenPlayed()
        }
    }

    private func played() {
        unplayed -= 1
        endWhenPlayed()
    }

    private func endWhenPlayed() {
        if made, unplayed == 0 { end() }
    }
}

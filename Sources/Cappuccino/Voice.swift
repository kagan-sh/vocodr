import CappuccinoCore
import CoreAudio
import Observation
import OSLog

/// The picked voice, spoken one sentence at a time through its engine and the player. When the pick
/// can't speak, a downloaded native voice speaks instead and `notice` says why.
@MainActor
@Observable
final class Voice {
    static let sample = "Hi, I'm Cappuccino. This is how I sound when I answer."

    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private(set) var phase = Phase.loading
    private(set) var speaking: CatalogEntry?
    /// Why the pick is not the one speaking, or why the last line was not spoken.
    var notice: String? {
        lineFailure ?? pickNotice
    }

    private var pickNotice: String?
    private var lineFailure: String?
    /// The voice that speaks for the pick, which may be a fallback; samples of other voices don't change it.
    private(set) var pick: VoicePick?
    /// A sample of another voice, playing on its own.
    private(set) var audition: Audition?
    /// Changes only when speech starts or ends: the queue itself changes with every chunk, and what
    /// watches this (the menu bar) should not redraw that often.
    private(set) var isSpeaking = false
    @ObservationIgnored private var queue = SpeechQueue() {
        didSet {
            if queue.isSpeaking != isSpeaking { isSpeaking = queue.isSpeaking }
        }
    }

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let library: ModelLibrary
    @ObservationIgnored private var engine: (any SpeechEngine)?
    @ObservationIgnored private let player = SpeechPlayer()
    @ObservationIgnored private var restarts = RestartGuard()
    @ObservationIgnored private var restart: Task<Void, Never>?
    @ObservationIgnored private var speaker: AudioDeviceID?
    /// Voices that kept stopping this session; the pick falls back past them.
    @ObservationIgnored private var broken: Set<String> = []
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.cappuccino", category: "voice")

    init(preferences: Preferences, library: ModelLibrary) {
        self.preferences = preferences
        self.library = library
    }

    var meter: LevelMeter { player.meter }
    var queued: Int { queue.queued }

    var state: VoiceState {
        switch phase {
        case .loading: .loading
        case .failed: .failed
        case .ready: isSpeaking ? .speaking : .ready
        }
    }

    func use(_ id: String) {
        preferences.voiceModel = id
        broken.remove(id)
        refresh()
    }

    /// Picks again after the person's pick or the models on disk changed; keeps a running voice that is still the pick.
    func refresh() {
        let catalog = library.catalog
        let pick = VoicePick.choose(preferred: preferences.voiceModel, catalog: catalog) {
            library.isReady($0) && !broken.contains($0.id)
        }
        self.pick = pick
        pickNotice = Self.notice(for: pick, catalog: catalog, broken: broken, installed: library.shelf.installed)
        guard let id = pick.speaking, let entry = catalog.entry(id) else {
            switchTo(nil)
            phase = .failed(notice ?? "No voice is downloaded. Open Settings › Models.")
            return
        }
        guard entry != speaking || engine == nil else { return }
        switchTo(entry)
    }

    /// The voice that speaks plays its sample in its queue, after what agents asked it to say. Another
    /// voice plays it on its own engine, so the voice that speaks keeps its place.
    func playSample(of entry: CatalogEntry) {
        guard entry != speaking else { return say(Self.sample) }
        audition?.end()
        audition = Audition(of: entry, steps: preferences.voiceSteps, on: speaker) { [weak self] in
            guard let self, audition?.entry == entry else { return }
            audition = nil
        }
    }

    func say(_ text: String) {
        logger.info("say: \(text.count) characters")
        apply(queue.enqueue(text))
    }

    func stop() {
        apply(queue.stop())
    }

    func useSpeaker(_ speaker: AudioDevice?) {
        guard let speaker else { return }
        logger.info("speaker: \(speaker.name, privacy: .public) (\(speaker.uid, privacy: .public))")
        self.speaker = speaker.id
        stop()
        player.route(to: speaker.id)
    }

    func hold(_ held: Bool) {
        player.setHeld(held)
    }

    func playClick() {
        player.playClick()
    }

    private func switchTo(_ entry: CatalogEntry?) {
        apply(queue.helperLost())
        restart?.cancel()
        restart = nil
        engine?.shutDown()
        engine = nil
        speaking = entry
        restarts = RestartGuard()
        guard let entry else { return }
        logger.info("voice: \(entry.id, privacy: .public)")
        start(entry)
    }

    private func start(_ entry: CatalogEntry) {
        let engine = Self.engine(for: entry)
        self.engine = engine
        phase = .loading
        player.use(sampleRate: engine.sampleRate)
        engine.start(
            onEvent: { [weak self, weak engine] event in
                guard let self, let engine, self.engine === engine else { return }
                handle(event)
            },
            onExit: { [weak self, weak engine] reason in
                guard let self, let engine, self.engine === engine else { return }
                engineExited(entry, reason)
            }
        )
    }

    static func engine(for entry: CatalogEntry) -> any SpeechEngine {
        let model = ModelLibrary.folder(of: entry.id)
        switch entry.engine {
        case .kokoro:
            return KokoroVoice(speaker: entry.speaker ?? "", model: model)
        case .helper, .parakeetV3, .parakeetV2, .sileroVAD, .uv:
            let environment = entry.requires.first.map(ModelLibrary.folder) ?? model
            return HelperVoice(voice: entry.id, model: model, environment: environment)
        }
    }

    private func handle(_ event: HelperEvent) {
        switch event {
        case .ready:
            logger.info("voice ready")
            restarts.ready(at: .now)
            phase = .ready
            player.warm()
            apply(queue.helperBecameReady())
        case .audio(let line, let samples):
            guard queue.received(chunkFor: line) else { return }
            if lineFailure != nil { lineFailure = nil }
            logger.info("line \(line): \(samples.count) samples scheduled")
            player.play(samples) { [weak self] in
                Task { @MainActor in self?.played(chunkFor: line) }
            }
        case .finished(let line):
            apply(queue.finished(line))
        case .failed(let line, let reason):
            lineFailure = "\(speaking?.name ?? "The voice") could not say a line: \(reason)"
            apply(queue.finished(line))
        }
    }

    private func played(chunkFor line: Int) {
        queue.played(chunkFor: line)
    }

    private func engineExited(_ entry: CatalogEntry, _ reason: String) {
        apply(queue.helperLost())
        engine = nil
        let again = restarts.stopped(at: .now)
        logger.error("\(entry.id, privacy: .public) exited (\(reason, privacy: .public)); starting again: \(again)")
        guard again else {
            broken.insert(entry.id)
            refresh()
            if speaking == entry { phase = .failed(reason) }
            return
        }
        phase = .loading
        restart = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, speaking == entry, engine == nil else { return }
            start(entry)
        }
    }

    private func apply(_ effects: [SpeechQueue.Effect]) {
        for effect in effects {
            switch effect {
            case .make(let line, let text): engine?.make(line: line, text: text, steps: preferences.voiceSteps)
            case .cancel(let line): engine?.cancel(through: line)
            case .flushPlayer: player.flush()
            }
        }
    }

    /// Why the pick is not the one speaking, in the words the status line shows.
    private static func notice(for pick: VoicePick, catalog: Catalog, broken: Set<String>, installed: Set<String>) -> String? {
        let missing: String
        switch pick {
        case .picked: return nil
        case .fallback(_, let id), .none(let id): missing = id
        }
        let name = catalog.entry(missing)?.name ?? missing
        let why = if broken.contains(missing) {
            "\(name) keeps stopping"
        } else if installed.contains(missing) {
            "the voice helper is not installed"
        } else {
            "\(name) is not downloaded"
        }
        guard let voice = pick.speaking.flatMap(catalog.entry) else {
            return "No voice can speak: \(why). Open Settings › Models."
        }
        return "Using \(voice.name): \(why)"
    }
}

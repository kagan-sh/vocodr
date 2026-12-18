import CappuccinoCore
import Observation
import OSLog

/// The picked voice, spoken one sentence at a time through its engine and the player. When the pick
/// can't speak, a downloaded native voice speaks instead and `notice` says why.
@MainActor
@Observable
final class Voice {
    private static let restartsBeforeGivingUp = 3
    private static let sample = "Hi, I'm Cappuccino. This is how I sound when I answer."

    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private(set) var phase = Phase.loading
    private(set) var speaking: CatalogEntry?
    private(set) var notice: String?
    /// The voice that speaks for the pick, which may be a fallback; samples of other voices don't change it.
    private(set) var pick: VoicePick?
    private var queue = SpeechQueue()

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let library: ModelLibrary
    @ObservationIgnored private var engine: (any SpeechEngine)?
    @ObservationIgnored private lazy var player = SpeechPlayer { [weak self] in self?.stop() }
    @ObservationIgnored private var failedStarts = 0
    /// Voices that kept stopping this session; the pick falls back past them.
    @ObservationIgnored private var broken: Set<String> = []
    /// A sample of a voice that is not the pick: the pick comes back when the sample has played.
    @ObservationIgnored private var auditioning = false
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.cappuccino", category: "voice")

    init(preferences: Preferences, library: ModelLibrary) {
        self.preferences = preferences
        self.library = library
    }

    var isSpeaking: Bool { queue.isSpeaking }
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
        notice = Self.notice(for: pick, catalog: catalog, broken: broken, installed: library.shelf.installed)
        guard let id = pick.speaking, let entry = catalog.entry(id) else {
            switchTo(nil)
            phase = .failed(notice ?? "No voice is downloaded. Open Settings › Models.")
            return
        }
        guard entry != speaking || engine == nil else { return }
        switchTo(entry)
    }

    func playSample(of entry: CatalogEntry) {
        stop()
        if entry != speaking {
            auditioning = true
            switchTo(entry)
        }
        say(Self.sample)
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
        stop()
        player.route(to: speaker.id)
    }

    func hold(_ held: Bool) {
        player.setHeld(held)
    }

    private func switchTo(_ entry: CatalogEntry?) {
        if entry?.id == preferences.voiceModel || entry == nil { auditioning = false }
        apply(queue.helperLost())
        engine?.shutDown()
        engine = nil
        speaking = entry
        failedStarts = 0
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
            failedStarts = 0
            phase = .ready
            apply(queue.helperBecameReady())
        case .audio(let line, let samples):
            guard queue.received(chunkFor: line) else { return }
            logger.info("line \(line): \(samples.count) samples scheduled")
            do {
                try player.play(samples) { [weak self] in
                    Task { @MainActor in self?.played(chunkFor: line) }
                }
            } catch {
                logger.error("no sound output: \(error.localizedDescription)")
                stop()
            }
        case .finished(let line):
            queue.finished(line)
            endAudition()
        }
    }

    private func played(chunkFor line: Int) {
        queue.played(chunkFor: line)
        endAudition()
    }

    private func endAudition() {
        guard auditioning, !queue.isSpeaking else { return }
        auditioning = false
        refresh()
    }

    private func engineExited(_ entry: CatalogEntry, _ reason: String) {
        apply(queue.helperLost())
        if phase != .ready { failedStarts += 1 }
        logger.error("\(entry.id, privacy: .public) exited (\(reason, privacy: .public)); failed starts in a row: \(self.failedStarts)")
        guard failedStarts < Self.restartsBeforeGivingUp else {
            broken.insert(entry.id)
            engine = nil
            refresh()
            if speaking == entry { phase = .failed(reason) }
            return
        }
        phase = .loading
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard speaking == entry else { return }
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

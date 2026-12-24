import CoreAudio
import OSLog
import Observation
import VocodrCore

/// The picked voice, spoken one sentence at a time through its engine and the player. When the pick
/// can't speak, a downloaded native voice speaks instead and `notice` says why.
@MainActor
@Observable
final class Voice {
    static let sample = "Hi, I'm Vocodr. This is how I sound when I answer."

    private(set) var phase = VoicePhase.loading
    private(set) var speaking: CatalogEntry?
    /// Why the pick is not the one speaking, or why the last line was not spoken.
    var notice: String? {
        lineFailure ?? pickNotice
    }

    private var pickNotice: String?
    private var lineFailure: String?
    private(set) var stallNotice: String?
    /// The voice that speaks for the pick, which may be a fallback; samples of other voices don't change it.
    private(set) var pick: VoicePick?
    /// A sample of another voice, playing on its own.
    private(set) var audition: Audition?
    /// Changes only when speech starts or ends: the queue itself changes with every chunk, and what
    /// watches this (the menu bar) should not redraw that often.
    private(set) var isSpeaking = false
    private(set) var speakingState: SpeakingState?
    @ObservationIgnored private var queue = SpeechQueue() {
        didSet {
            if queue.isSpeaking != isSpeaking {
                isSpeaking = queue.isSpeaking
                if isSpeaking { watchForStalls() }
            }
            if queue.speakingState != speakingState {
                speakingState = queue.speakingState
            }
        }
    }

    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let library: ModelLibrary
    @ObservationIgnored private(set) var engine: (any SpeechEngine)?
    @ObservationIgnored let exports = VoiceExports()
    @ObservationIgnored private let player: any SpeechOutput
    @ObservationIgnored private let engineFactory: (CatalogEntry, Catalog) -> any SpeechEngine
    @ObservationIgnored private let ready: (CatalogEntry) -> Bool
    @ObservationIgnored private var restarts = RestartGuard()
    @ObservationIgnored private var restart: Task<Void, Never>?
    @ObservationIgnored private var speaker: AudioDeviceID?
    @ObservationIgnored private var stallWatch: Task<Void, Never>?
    // Voices that kept stopping this session; the pick falls back past them.
    @ObservationIgnored private var broken: Set<String> = []
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "voice")

    init(
        preferences: Preferences, library: ModelLibrary, speech: (any SpeechOutput)? = nil,
        engine: ((CatalogEntry, Catalog) -> any SpeechEngine)? = nil,
        ready: ((CatalogEntry) -> Bool)? = nil
    ) {
        self.preferences = preferences
        self.library = library
        player = speech ?? SpeechPlayer()
        engineFactory = engine ?? { Voice.engine(for: $0, in: $1) }
        self.ready = ready ?? { library.isReady($0) }
        player.use(pace: preferences.pace.rawValue)
    }

    var meter: LevelMeter { player.meter }
    var queued: Int { queue.queued }
    var voiceSteps: Int { preferences.voiceSteps }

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
            ready($0) && !broken.contains($0.id)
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
        guard entry != speaking else {
            say(Self.sample, tone: .normal)
            return
        }
        audition?.end()
        audition = Audition(
            of: entry, in: library.catalog, steps: preferences.voiceSteps, pace: preferences.pace, on: speaker
        ) {
            [weak self] in
            guard let self, audition?.entry == entry else { return }
            audition = nil
        }
    }

    @discardableResult
    func say(
        _ text: String,
        tone: Tone,
        identity: SpeakerIdentity = SpeakerIdentity(),
        requestedVoice: String? = nil
    ) -> String? {
        logger.info("say: \(text.count) characters, \(tone.rawValue, privacy: .public)")
        let resolution = VoiceResolution.resolve(
            requested: requestedVoice, active: speaking, catalog: library.catalog, isReady: library.isReady)
        let speaker: String?
        let fallbackNotice: String?
        switch resolution {
        case .active:
            speaker = nil
            fallbackNotice = nil
        case .speaker(let override):
            speaker = override
            fallbackNotice = nil
        case .fallback(let notice):
            speaker = nil
            fallbackNotice = notice
        }
        let wasSpeaking = isSpeaking
        apply(queue.enqueue(text, tone: tone, identity: identity, speaker: speaker))
        if isSpeaking, !wasSpeaking, phase == .ready { play(.reply) }
        return fallbackNotice
    }

    func skipCurrent() {
        apply(queue.skipCurrent())
    }

    func stop() {
        apply(queue.stop())
    }

    func use(pace: Pace) {
        preferences.pace = pace
        player.use(pace: pace.rawValue)
    }

    func useSpeaker(_ speaker: AudioDevice?) {
        guard let speaker else { return }
        logger.info("speaker: \(speaker.name, privacy: .public) (\(speaker.uid, privacy: .public))")
        self.speaker = speaker.id
        stop()
        player.route(to: speaker.id)
    }

    func hold(_ held: Bool) {
        queue.hold(held)
        player.setHeld(held)
    }

    @discardableResult
    func play(_ cue: Cue) -> Task<Void, Never>? {
        guard preferences.playsSounds else { return nil }
        return Task.detached(priority: .userInitiated) { [player] in await player.play(cue) }
    }

    private func switchTo(_ entry: CatalogEntry?) {
        exports.failAll("The voice changed while exporting.")
        apply(entry == nil ? queue.helperLost() : queue.helperReplaced())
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
        let engine = engineFactory(entry, library.catalog)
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

    static func engine(for entry: CatalogEntry, in catalog: Catalog) -> any SpeechEngine {
        let folders = ModelLibrary.folders
        let model = folders.folder(of: catalog.weights(of: entry).id)
        let speaker = entry.speaker ?? ""
        switch entry.engine {
        case .kokoro:
            let pack = entry.files.first.map { folders.url(of: $0.file, from: $0.source, in: entry.id) }
            return KokoroVoice(speaker: speaker, model: model, pack: pack)
        case .caramel2, .qwen3TTS, .parakeetV3, .parakeetV2, .parakeetUltra, .parakeetRedux, .sileroVAD, .uv:
            let environment = catalog.environment(of: entry).map { folders.folder(of: $0.id) } ?? model
            return HelperVoice(family: entry.engine.rawValue, speaker: speaker, model: model, environment: environment)
        }
    }

    private func handle(_ event: HelperEvent) {
        if exports.handle(event) { return }
        switch event {
        case .ready:
            logger.info("voice ready")
            restarts.ready(at: .now)
            phase = .ready
            player.warm()
            apply(queue.helperBecameReady())
        case .audio(let line, let samples):
            guard let engine else { return }
            let duration = Duration.seconds(Double(samples.count) / engine.sampleRate / preferences.pace.rawValue)
            guard queue.received(chunkFor: line, lasting: duration) else { return }
            if lineFailure != nil { lineFailure = nil }
            logger.info("line \(line): \(samples.count) samples scheduled")
            player.play(samples) { [weak self] in
                Task { @MainActor in self?.queue.played(chunkFor: line) }
            }
        case .finished(let line):
            apply(queue.finished(line))
        case .failed(let line, let reason):
            lineFailure = "\(speaking?.name ?? "The voice") could not say a line: \(reason)"
            apply(queue.finished(line))
        }
    }

    private func watchForStalls() {
        stallWatch?.cancel()
        stallWatch = Task { [weak self] in
            while let self, isSpeaking, !Task.isCancelled {
                let effects = queue.checkStall(at: .now, paused: exports.isBusy)
                if !effects.isEmpty { stalled(effects) }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func stalled(_ effects: [SpeechQueue.Effect]) {
        let notice =
            effects.contains(.restartHelper)
            ? "\(speaking?.name ?? "The voice") stopped making sound, so it is starting again."
            : "Nothing played for \(SpeechQueue.stallLimit.components.seconds) seconds, so a line was skipped."
        logger.error("speech stalled; lines dropped")
        lineFailure = notice
        stallNotice = notice
        apply(effects)
        Task {
            try? await Task.sleep(for: .seconds(3))
            if stallNotice == notice { stallNotice = nil }
        }
    }

    private func engineExited(_ entry: CatalogEntry, _ reason: String) {
        exports.failAll(reason)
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
            case .make(let line, let text, let tone, let speaker):
                engine?.make(line: line, text: text, steps: preferences.voiceSteps, tone: tone, speaker: speaker)
            case .cancel(let line): engine?.cancel(through: line)
            case .flushPlayer: player.flush()
            case .restartHelper:
                guard let engine, let speaking else { continue }
                engine.shutDown()
                engineExited(speaking, "it stopped making sound")
            }
        }
    }

    // Why the pick is not the one speaking, in the words the status line shows.
    private static func notice(for pick: VoicePick, catalog: Catalog, broken: Set<String>, installed: Set<String>)
        -> String?
    {
        let missing: String
        switch pick {
        case .picked: return nil
        case .fallback(_, let id), .none(let id): missing = id
        }
        let name = catalog.entry(missing)?.name ?? missing
        let why =
            if broken.contains(missing) {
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

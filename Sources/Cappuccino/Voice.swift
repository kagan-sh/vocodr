import CappuccinoCore
import Observation
import OSLog

/// Caramel-2 male, spoken one sentence at a time through the helper and the player.
@MainActor
@Observable
final class Voice {
    static let name = "caramel-2-male"
    static let stepChoices = [7, 12, 16]
    private static let stepsKey = "voiceSteps"
    private static let restartsBeforeGivingUp = 3

    enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    private(set) var phase = Phase.loading
    var steps = UserDefaults.standard.object(forKey: stepsKey) as? Int ?? 12 {
        didSet { UserDefaults.standard.set(steps, forKey: Self.stepsKey) }
    }
    private var queue = SpeechQueue()

    @ObservationIgnored private let helper = VoiceHelper()
    @ObservationIgnored private lazy var player = SpeechPlayer { [weak self] in self?.stop() }
    @ObservationIgnored private var failedStarts = 0
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.cappuccino", category: "voice")

    var isSpeaking: Bool { queue.isSpeaking }
    var queued: Int { queue.queued }

    var state: VoiceState {
        switch phase {
        case .loading: .loading
        case .failed: .failed
        case .ready: isSpeaking ? .speaking : .ready
        }
    }

    func start() {
        do {
            try helper.start(onEvent: { [weak self] in self?.handle($0) }, onExit: { [weak self] in self?.helperExited() })
            phase = .loading
        } catch .notInstalled {
            phase = .failed("The voice is not installed. Run Scripts/install.sh.")
        } catch {
            phase = .failed("The voice did not start: \(error). See \(VoiceHelper.log.path(percentEncoded: false)).")
        }
    }

    func say(_ text: String) {
        logger.info("say: \(text.count) characters")
        apply(queue.enqueue(text))
    }

    func stop() {
        apply(queue.stop())
    }

    func hold(_ held: Bool) {
        player.setHeld(held)
    }

    private func handle(_ event: HelperEvent) {
        switch event {
        case .ready:
            logger.info("helper ready")
            failedStarts = 0
            phase = .ready
            apply(queue.helperBecameReady())
        case .audio(let line, let samples):
            guard queue.received(chunkFor: line) else { return }
            logger.info("line \(line): \(samples.count) samples scheduled")
            do {
                try player.play(samples) { [weak self] in
                    Task { @MainActor in self?.queue.played(chunkFor: line) }
                }
            } catch {
                logger.error("no sound output: \(error.localizedDescription)")
                stop()
            }
        case .finished(let line):
            queue.finished(line)
        }
    }

    private func helperExited() {
        apply(queue.helperLost())
        if phase != .ready { failedStarts += 1 }
        logger.error("helper exited; failed starts in a row: \(self.failedStarts)")
        guard failedStarts < Self.restartsBeforeGivingUp else {
            phase = .failed("The voice keeps stopping. See \(VoiceHelper.log.path(percentEncoded: false)).")
            return
        }
        phase = .loading
        Task {
            try? await Task.sleep(for: .seconds(2))
            start()
        }
    }

    private func apply(_ effects: [SpeechQueue.Effect]) {
        for effect in effects {
            switch effect {
            case .make(let line, let text): helper.make(line: line, text: text, steps: steps)
            case .cancel(let line): helper.cancel(through: line)
            case .flushPlayer: player.flush()
            }
        }
    }
}

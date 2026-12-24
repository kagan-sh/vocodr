import AppKit
import IOKit.ps
import QuartzCore
import VocodrCore

@MainActor
final class SquareLife {
    private static let typingCheck = 15.0
    private static let settling = 0.8
    private let view: SquareView
    private let mood: () -> SquareMood
    private let drift: () -> (side: Double, duration: Double)?
    private let field: () -> CGRect?
    private let squareFrame: () -> CGRect?
    private var face: SquareFace?
    private var motion = SquareMotion(holding: .rest)
    private var startedAt = 0.0
    private var tricks = SquareTricks()
    private var mind = SquareMind()
    private var blinks = SquareBlinks()
    private var looks = SquareLooks()
    private var listener = SquareListener()
    private var speaker = SquareSpeaker()
    private var breath: SquareBreath?
    private var lastLean = 0.0
    private var dragLean = 0.0
    private var lastUse = CACurrentMediaTime()
    private var nextTrick = 0.0
    private var loop: Task<Void, Never>?
    private var generator = SystemRandomNumberGenerator()
    private var settledPose: SquarePose?
    var isSeen = true {
        didSet {
            guard isSeen != oldValue else { return }
            if isSeen { run() } else { pause() }
        }
    }

    init(
        view: SquareView, mood: @escaping () -> SquareMood,
        drift: @escaping () -> (side: Double, duration: Double)?,
        field: @escaping () -> CGRect?, squareFrame: @escaping () -> CGRect?
    ) {
        self.view = view
        self.mood = mood
        self.drift = drift
        self.field = field
        self.squareFrame = squareFrame
    }

    func begin(_ next: SquareFace) {
        let now = CACurrentMediaTime()
        if next != face {
            listener = SquareListener()
            speaker = SquareSpeaker()
            lastLean = 0
            view.headOffset.removeAnimation(forKey: "voice")
            view.dialOffset.removeAnimation(forKey: "glance")
        }
        if next != .resting || face != .resting {
            lastUse = now
            mind.use(at: now)
            nextTrick = now + 3
        }
        face = next
        run()
    }

    func smile() {
        let now = CACurrentMediaTime()
        lastUse = now
        let response = mind.click(at: now)
        guard canAnimate else { return }
        let variation = SquareVariation.random(energy: mind.energy, using: &generator)
        play(
            SquareMotion(from: moment, duration: response.duration / variation.tempo + Self.settling) { time in
                response.pose(at: time * variation.tempo, side: variation.side).scaled(
                    toward: .rest, by: variation.scale)
            })
        settledPose = face == .resting ? .rest : nil
        sleep(motion.duration)
    }

    func hear(_ raw: Float, as shown: SquareFace) {
        let level = min(max((Double(raw) - 0.35) / 0.45, 0), 1)
        let now = CACurrentMediaTime()
        view.hear(level, as: shown)
        if shown == .hearing, let nod = listener.hear(level, at: now) { view.nod(nod) }
        if shown == .hearing, abs(listener.lean - lastLean) > 0.025 {
            lastLean = listener.lean
            view.turn(min(max(lastLean, 0), 0.35) * 0.45, over: 0.28)
        }
        guard shown == .speaking, let event = speaker.hear(level, at: now) else { return }
        switch event {
        case .beat(let strength): view.beat(strength)
        case .glanceAside(let side): view.glance(side)
        }
    }

    func drag(velocityX: Double) {
        dragLean = SquareDrag.lean(velocityX: velocityX)
        guard canAnimate else { return }
        view.turn(dragLean, over: 0.12)
    }

    func drop() {
        defer { dragLean = 0 }
        guard canAnimate else { return }
        view.drop(from: dragLean)
    }

    func end() {
        face = nil
        pause()
    }

    private var canAnimate: Bool {
        isSeen && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func pause() {
        loop?.cancel()
        loop = nil
        breath = nil
        view.bouncesDots = false
        view.stopOverlays()
        play(SquareMotion(holding: motion.end.pose))
        mind.advance(to: CACurrentMediaTime())
    }

    func run() {
        guard isSeen, face != nil else { return }
        sleep(step())
    }

    private func sleep(_ delay: Double?) {
        loop?.cancel()
        loop = Task { [weak self] in
            var wait = delay
            while let seconds = wait {
                try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(seconds / 20))
                guard !Task.isCancelled else { return }
                wait = self?.step()
            }
        }
    }

    private func step() -> Double? {
        guard let face else { return nil }
        let now = CACurrentMediaTime()
        mind.advance(to: now)
        let reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let isOnBattery = Self.isOnBattery
        let limits = SquareLimits(
            reducesMotion: reducesMotion, isLowPower: isLowPower, isOnBattery: isOnBattery,
            secondsSinceKey: face == .resting
                ? CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) : .infinity)
        let isDozing = face == .resting && now - lastUse > SquareTricks.dozesAfter
        view.bouncesDots = face == .thinking && !reducesMotion
        if reducesMotion { return stillStep(face) }
        if face != .resting { return faceStep(face, now: now, limits: limits) }
        return restStep(now: now, limits: limits, isLowPower: isLowPower, isOnBattery: isOnBattery, isDozing: isDozing)
    }

    private func restStep(
        now: Double, limits: SquareLimits, isLowPower: Bool, isOnBattery: Bool, isDozing: Bool
    ) -> Double? {
        updateBreath(limits.hovers, sleepy: isDozing)
        if !limits.doesTricks { view.face.setBlinking(nil) }
        if limits.doesTricks, !isDozing, now >= nextTrick,
            let trick = tricks.pick(at: now, quiet: now - lastUse, mood: mood(), mind: mind, using: &generator)
        {
            let played = perform(trick, now: now, sleepy: isDozing, blinksAllowed: limits.hovers)
            let gap = SquareTricks.gap(quiet: now - lastUse, mood: mood(), using: &generator)
            nextTrick = now + played + gap
            if played > 0 { return played }
        }
        let base = isDozing ? SquarePose.dozing : .rest
        if base != settledPose {
            if !limits.hovers { view.face.setBlinking(nil) }
            play(SquareMotion(from: moment, duration: Self.settling) { _ in base })
            settledPose = base
            return motion.duration
        }
        if isDozing, isOnBattery { return nil }
        if isLowPower { return 60 }
        let wait = max(nextTrick - now, isDozing ? Self.typingCheck : 5)
        let delay = isOnBattery ? max(wait, Self.typingCheck) : min(Self.typingCheck, wait)
        if isOnBattery, limits.doesTricks {
            let plan = SquareBlinks.brief(using: &generator)
            view.face.setBlinking(plan)
            if let side = plan.blinks.first?.gazeShift { view.glance(side) }
        } else if !isOnBattery, limits.hovers {
            planIdle(now: now, delay: delay, sleepy: isDozing)
        } else {
            view.face.setBlinking(nil)
        }
        return delay
    }

    private func pickLook(_ mode: SquareLookMode, now: Double) -> SquareLookTarget? {
        looks.pick(
            mode: mode, square: squareFrame() ?? .zero, field: field(), pointer: NSEvent.mouseLocation,
            now: now, using: &generator)
    }

    private func faceStep(_ face: SquareFace, now: Double, limits: SquareLimits) -> Double? {
        updateBreath(limits.hovers, sleepy: false)
        let mode: SquareLookMode =
            switch face {
            case .hearing: .dictating
            case .speaking: .speaking
            case .thinking: .thinking
            default: .resting
            }
        let look = face.isStill ? nil : pickLook(mode, now: now)
        let hold = look.map { _ in Double.random(in: 1...3, using: &generator) } ?? 0
        let cycle = face.isStill ? 1 : SquareFace.cycle
        let next = SquareMotion(from: moment, duration: cycle) { time in
            var pose = face.pose(at: time)
            if let look, time < hold {
                pose[.turn] += look.turn
                pose[.nod] += look.nod
            }
            return pose
        }
        let plan =
            limits.hovers
            ? blinks.plan(from: now, through: now + (face.isStill ? 60 : cycle), sleepy: false, using: &generator) : nil
        view.face.setBlinking(plan)
        play(next)
        settledPose = nil
        return face.isStill ? nil : cycle
    }

    private func stillStep(_ face: SquareFace) -> Double? {
        updateBreath(false, sleepy: false)
        view.stopOverlays()
        var pose = SquarePose.rest
        pose[.eye] = face.pose(at: 0)[.eye]
        play(SquareMotion(holding: pose))
        return face == .resting ? 60 : nil
    }

    private func updateBreath(_ enabled: Bool, sleepy: Bool) {
        let next = enabled ? SquareBreath(energy: mind.energy, sleepy: sleepy) : nil
        guard next?.needsRestart(from: breath) ?? (breath != nil) else { return }
        breath = next
        view.setBreath(next)
    }

    private func planIdle(now: Double, delay: Double, sleepy: Bool) {
        let plan = blinks.plan(from: now, through: now + delay, sleepy: sleepy, dozing: sleepy, using: &generator)
        view.face.setBlinking(plan)
        let shifts = plan.blinks.compactMap { blink in
            blink.gazeShift.map { (at: blink.at + (blink.dips.first?.close ?? 0), side: $0) }
        }
        let target = pickLook(sleepy ? .dozing : .resting, now: now)
        if let motion = SquareGaze.idleMotion(
            from: moment.pose, to: target ?? .forward, duration: delay, shifts: shifts, dozing: sleepy,
            using: &generator)
        {
            play(motion)
        }
    }

    private func perform(_ trick: SquareTrick, now: Double, sleepy: Bool, blinksAllowed: Bool) -> Double {
        let variation = SquareVariation.random(energy: mind.energy, using: &generator)
        let slide = trick == .drift ? drift() : nil
        if trick == .drift, slide == nil { return 0 }
        let side = slide?.side ?? variation.side
        let duration = slide?.duration ?? trick.duration * variation.tempo
        let pace = trick.duration / duration
        let next = SquareMotion(from: moment, duration: duration + Self.settling) { time in
            trick.pose(at: time * pace, side: side).scaled(toward: .rest, by: variation.scale)
        }
        play(next)
        settledPose = nil
        if blinksAllowed {
            view.face.setBlinking(
                blinks.plan(from: now, through: now + next.duration, sleepy: sleepy, using: &generator))
        }
        return next.duration
    }

    private var moment: SquareMotion.Moment { motion.moment(at: CACurrentMediaTime() - startedAt) }

    private func play(_ next: SquareMotion) {
        motion = next
        startedAt = CACurrentMediaTime()
        view.play(next)
    }

    private static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey
    }
}

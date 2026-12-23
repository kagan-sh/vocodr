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
    private var face: SquareFace?
    private var motion = SquareMotion(holding: .rest)
    private var startedAt = 0.0
    private var tricks = SquareTricks()
    private var lastUse = CACurrentMediaTime()
    private var nextTrick = 0.0
    private var loop: Task<Void, Never>?
    private var generator = SystemRandomNumberGenerator()
    var isSeen = true {
        didSet {
            guard isSeen != oldValue else { return }
            if isSeen { run() } else { pause() }
        }
    }

    init(
        view: SquareView, mood: @escaping () -> SquareMood,
        drift: @escaping () -> (side: Double, duration: Double)?
    ) {
        self.view = view
        self.mood = mood
        self.drift = drift
    }

    func begin(_ next: SquareFace) {
        let now = CACurrentMediaTime()
        if next != .resting || face != .resting {
            lastUse = now
            nextTrick = now + 3
        }
        face = next
        run()
    }

    func smile() {
        lastUse = CACurrentMediaTime()
        guard
            isSeen, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
            !ProcessInfo.processInfo.isLowPowerModeEnabled
        else { return }
        perform(.perkUp)
        sleep(motion.duration)
    }

    func end() {
        face = nil
        pause()
    }

    private func pause() {
        loop?.cancel()
        loop = nil
        view.hovers = false
        view.blinks = false
        view.bouncesDots = false
        play(SquareMotion(holding: motion.end.pose))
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
        let reducesMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let isOnBattery = Self.isOnBattery
        let limits = SquareLimits(
            reducesMotion: reducesMotion, isLowPower: isLowPower, isOnBattery: isOnBattery,
            secondsSinceKey: face == .resting
                ? CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) : .infinity)
        let now = CACurrentMediaTime()
        let isDozing = face == .resting && now - lastUse > SquareTricks.dozesAfter
        view.hovers = limits.hovers
        view.blinks = limits.hovers && !isDozing
        view.bouncesDots = face == .thinking && !reducesMotion
        if reducesMotion {
            var pose = SquarePose.rest
            pose[.eye] = face.pose(at: 0)[.eye]
            play(SquareMotion(holding: pose))
            return face == .resting ? 60 : nil
        }
        guard face == .resting else {
            play(SquareMotion(from: moment, duration: face.isStill ? 1 : SquareFace.cycle, target: face.pose(at:)))
            return face.isStill ? nil : motion.duration
        }
        if limits.doesTricks, now >= nextTrick, !(isDozing && isOnBattery),
            let trick = tricks.pick(at: now, quiet: now - lastUse, mood: mood(), using: &generator)
        {
            perform(trick)
            nextTrick =
                now + motion.duration + SquareTricks.gap(quiet: now - lastUse, mood: mood(), using: &generator)
            return motion.duration
        }
        let base = isDozing ? SquarePose.dozing : .rest
        if base != settledPose {
            play(SquareMotion(from: moment, duration: Self.settling) { _ in base })
            settledPose = base
            return motion.duration
        }
        if isDozing, isOnBattery { return nil }
        if isLowPower { return 60 }
        return !isOnBattery ? min(Self.typingCheck, max(nextTrick - now, 5)) : max(nextTrick - now, Self.typingCheck)
    }

    private var settledPose: SquarePose?

    private func perform(_ trick: SquareTrick) {
        var side = Bool.random(using: &generator) ? 1.0 : -1
        var duration = trick.duration
        if trick == .drift {
            guard let slide = drift() else { return }
            (side, duration) = slide
        }
        let pace = trick.duration / duration
        play(
            SquareMotion(from: moment, duration: duration + Self.settling) { time in
                trick.pose(at: time * pace, side: side)
            })
    }

    private var moment: SquareMotion.Moment { motion.moment(at: CACurrentMediaTime() - startedAt) }

    private func play(_ next: SquareMotion) {
        motion = next
        startedAt = CACurrentMediaTime()
        settledPose = nil
        view.play(next)
    }

    private static var isOnBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey
    }
}

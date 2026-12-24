import Foundation

public struct SquareListener: Sendable {
    public private(set) var lean = 0.0
    private var speaking = false
    private var start = 0.0
    private var peak = 0.0
    private var quiet: Double?
    private var soft = 0.0
    private var last: Double?
    private var lastNod = -Double.infinity

    public init() {}

    public mutating func hear(_ raw: Double, at time: Double) -> Double? {
        let level = min(max(raw, 0), 1)
        let dt = last.map { min(max(time - $0, 0), 0.5) } ?? 0
        last = time
        if level >= 0.32 {
            if !speaking { start = time }
            speaking = true
            peak = max(peak, level)
            quiet = nil
        } else if level <= 0.12 {
            if speaking, quiet == nil { quiet = time }
        } else {
            quiet = nil
        }
        var nod: Double?
        if speaking, let quiet, time - quiet >= 0.28, quiet - start >= 0.25, time - lastNod >= 0.45 {
            nod = min(1, max(0.25, peak))
            lastNod = time
            speaking = false
            self.quiet = nil
            peak = 0
        }
        if level >= 0.1, level < 0.32 {
            soft += dt
            if soft >= 0.35 { lean = min(0.35, 0.12 + level * 0.6) }
        } else if level >= 0.32 {
            soft = 0
            lean = max(0, lean - dt * 2)
        } else {
            soft = max(0, soft - dt * 0.5)
            lean = max(0, lean - dt * 0.8)
        }
        return nod
    }
}

public struct SquareSpeaker: Sendable {
    public enum Event: Equatable, Sendable {
        case beat(Double)
        case glanceAside(Double)
    }

    private var lastLevel = 0.0
    private var lastBeat = -Double.infinity
    private var quiet: Double?
    private var spoke = false
    private var glanced = false
    private var side = 1.0

    public init() {}

    public mutating func hear(_ raw: Double, at time: Double) -> Event? {
        let level = min(max(raw, 0), 1)
        defer { lastLevel = level }
        var event: Event?
        if level >= 0.5, level - lastLevel >= 0.1, time - lastBeat >= 0.12 {
            lastBeat = time
            event = .beat(min(1, max(0.35, (level - 0.5) / 0.5)))
        }
        if level >= 0.3 {
            spoke = true
            quiet = nil
            glanced = false
        } else if level <= 0.16, spoke {
            if quiet == nil { quiet = time }
            if let quiet, time - quiet >= 0.3, !glanced {
                glanced = true
                event = event ?? .glanceAside(side)
                side = -side
            }
        } else {
            quiet = nil
        }
        return event
    }
}

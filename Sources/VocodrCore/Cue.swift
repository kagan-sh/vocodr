import Foundation

public enum Cue: CaseIterable, Sendable {
    case press, call, reply

    public var duration: Double {
        switch self {
        case .press: 0.13
        case .call: 0.4
        case .reply: 0.36
        }
    }

    private var taps: [(pitch: Double, at: Double, decay: Double, level: Double)] {
        switch self {
        case .press: [(784, 0, 0.032, 0.425)]
        case .call: [(587, 0, 0.05, 0.322), (880, 0.11, 0.07, 0.368)]
        case .reply: [(659, 0, 0.045, 0.301), (440, 0.1, 0.07, 0.352)]
        }
    }

    public func samples(rate: Double) -> [Float] {
        let count = Int(duration * rate)
        return (0..<count).map { index in
            let fade = min(1, Double(count - 1 - index) / (0.012 * rate))
            return Float(fade * taps.reduce(0) { $0 + Self.tap($1, at: Double(index) / rate - $1.at) })
        }
    }

    private static func tap(
        _ tap: (pitch: Double, at: Double, decay: Double, level: Double), at time: Double
    ) -> Double {
        guard time > 0 else { return 0 }
        let phase = 2 * .pi * tap.pitch * time
        let ring = sin(phase) * exp(-time / tap.decay) + 0.35 * sin(3.93 * phase) * exp(-4 * time / tap.decay)
        return tap.level * min(1, time / 0.001) * ring
    }
}

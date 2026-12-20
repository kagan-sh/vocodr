import Foundation

/// What Vocodr writes on the voice helper's stdin, one JSON object per line.
public enum HelperRequest: Equatable, Sendable {
    case make(line: Int, text: String, steps: Int, tone: Tone, speaker: String? = nil)
    /// Drops every line up to and including this one.
    case cancel(through: Int)

    public var jsonLine: Data {
        let object: [String: any Sendable] =
            switch self {
            case .make(let line, let text, let steps, let tone, let speaker):
                {
                    var dict: [String: any Sendable] = [
                        "id": line, "text": text, "steps": steps, "tone": tone.rawValue,
                    ]
                    if let speaker { dict["speaker"] = speaker }
                    return dict
                }()
            case .cancel(let line): ["cancel": line]
            }
        let json = (try? JSONSerialization.data(withJSONObject: object, options: .sortedKeys)) ?? Data()
        return json + [UInt8(ascii: "\n")]
    }
}

/// What the voice helper writes on stdout. Each frame is a little-endian header
/// (`UInt32` line id, `Int32` sample count) then that many `Float32` samples at 48 kHz.
/// Id 0 with no samples: the model is loaded and warm. Any other id with no samples: that line is done.
public enum HelperEvent: Equatable, Sendable {
    case ready
    case audio(line: Int, samples: [Float])
    case finished(line: Int)
    /// The line could not be made; nothing more comes for it.
    case failed(line: Int, reason: String)
}

extension HelperFrameDecoder {
    @concurrent
    public static func events<Frames: AsyncSequence & Sendable>(
        from frames: Frames,
        onEvent: @escaping @MainActor (HelperEvent) -> Void
    ) async where Frames.Element == Data, Frames.Failure == Never {
        var decoder = HelperFrameDecoder()
        for await data in frames {
            let events = decoder.decode(data)
            if !events.isEmpty {
                await MainActor.run { events.forEach(onEvent) }
            }
        }
    }
}

public struct HelperFrameDecoder: Sendable {
    private static let headerSize = 8
    private var buffer = Data()

    public init() {}

    public mutating func decode(_ data: Data) -> [HelperEvent] {
        buffer.append(data)
        var events: [HelperEvent] = []
        var start = buffer.startIndex
        while buffer.endIndex - start >= Self.headerSize {
            let line = Int(readUInt32(at: start))
            let count = Int(Int32(bitPattern: readUInt32(at: start + 4)))
            let end = start + Self.headerSize + max(count, 0) * 4
            guard buffer.endIndex >= end else { break }
            if count > 0 {
                let samples = buffer[(start + Self.headerSize)..<end].withUnsafeBytes {
                    $0.bindMemory(to: UInt32.self).map { Float(bitPattern: UInt32(littleEndian: $0)) }
                }
                events.append(.audio(line: line, samples: samples))
            } else {
                events.append(line == 0 ? .ready : .finished(line: line))
            }
            start = end
        }
        buffer.removeSubrange(buffer.startIndex..<start)
        return events
    }

    private func readUInt32(at index: Int) -> UInt32 {
        buffer[index..<(index + 4)].withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(as: UInt32.self)) }
    }
}

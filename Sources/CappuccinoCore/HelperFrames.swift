import Foundation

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

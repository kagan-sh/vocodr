import Foundation

public enum ExportFormat: String, CaseIterable, Equatable, Sendable {
    case m4a
    case wav

    public static func from(path: String) -> ExportFormat? {
        let ext = URL(filePath: path).pathExtension.lowercased()
        return ExportFormat(rawValue: ext)
    }

    public static var supportedList: String {
        allCases.map { ".\($0.rawValue)" }.joined(separator: " or ")
    }
}

public struct VoiceExportQueue: Sendable {
    public enum Outcome: Equatable, Sendable {
        case buffered
        case finished([Float])
        case failed(String)
    }

    public static let baseLine = 1_000_000_000

    private var nextLine = baseLine
    private var samplesByLine: [Int: [Float]] = [:]

    public init() {}

    public var isEmpty: Bool {
        samplesByLine.isEmpty
    }

    public mutating func claimLine() -> Int {
        nextLine += 1
        return nextLine
    }

    public mutating func begin(line: Int) {
        samplesByLine[line] = []
    }

    @discardableResult
    public mutating func cancel(line: Int) -> Bool {
        samplesByLine.removeValue(forKey: line) != nil
    }

    public mutating func handle(_ event: HelperEvent) -> (line: Int, outcome: Outcome)? {
        switch event {
        case .ready:
            return nil
        case .audio(let line, let chunk):
            guard samplesByLine[line] != nil else { return nil }
            samplesByLine[line, default: []] += chunk
            return (line, .buffered)
        case .finished(let line):
            guard let samples = samplesByLine.removeValue(forKey: line) else { return nil }
            return (line, .finished(samples))
        case .failed(let line, let reason):
            guard samplesByLine.removeValue(forKey: line) != nil else { return nil }
            return (line, .failed(reason))
        }
    }

    public mutating func drainAll() -> [Int] {
        let lines = Array(samplesByLine.keys)
        samplesByLine.removeAll()
        return lines
    }
}

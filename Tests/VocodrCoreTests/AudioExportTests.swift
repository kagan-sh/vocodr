import AVFoundation
import Foundation
import Testing
import VocodrCore

struct AudioExportTests {
    private static func sineWave(sampleRate: Double, seconds: Double = 0.25) -> [Float] {
        let count = Int(sampleRate * seconds)
        return (0..<count).map { i in
            Float(sin(2.0 * .pi * 440.0 * Double(i) / sampleRate)) * 0.25
        }
    }

    @Test(arguments: [
        (24_000.0, "m4a"),
        (48_000.0, "m4a"),
        (24_000.0, "wav"),
        (48_000.0, "wav"),
    ])
    func writesReadableAudioAtBothKokoroAndHelperSampleRates(sampleRate: Double, ext: String) async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "vocodr-export-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let out = dir.appending(path: "clip.\(ext)")

        let samples = Self.sineWave(sampleRate: sampleRate)
        try await AudioExport.write(samples, sampleRate: sampleRate, to: out)

        let file = try AVAudioFile(forReading: out)
        #expect(file.length > 0)
        #expect(file.fileFormat.channelCount == 1)
    }

    @Test func atomicallyReplacesExistingFileAndRefusesDirectories() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "vocodr-export-dir-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let out = dir.appending(path: "clip.wav")
        let samples = Self.sineWave(sampleRate: 24_000)

        try await AudioExport.write(samples, sampleRate: 24_000, to: out)
        try await AudioExport.write(samples, sampleRate: 24_000, to: out)
        #expect(FileManager.default.fileExists(atPath: out.path(percentEncoded: false)))

        let existingDir = dir.appending(path: "folder.m4a", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: existingDir, withIntermediateDirectories: true)
        await #expect(throws: AudioExportError.destinationIsDirectory) {
            try await AudioExport.write(samples, sampleRate: 24_000, to: existingDir)
        }
        #expect(FileManager.default.fileExists(atPath: existingDir.path(percentEncoded: false)))
    }

    @Test func rejectsEmptyAudioAndUnsupportedFormat() async {
        let out = FileManager.default.temporaryDirectory.appending(path: "vocodr-empty-\(UUID().uuidString).m4a")
        await #expect(throws: AudioExportError.emptyAudio) {
            try await AudioExport.write([], sampleRate: 24_000, to: out)
        }
        let mp3 = FileManager.default.temporaryDirectory.appending(path: "vocodr-bad-\(UUID().uuidString).mp3")
        await #expect(throws: AudioExportError.unsupportedFormat(".mp3")) {
            try await AudioExport.write([0.1, 0.2], sampleRate: 24_000, to: mp3)
        }
    }
}

struct VoiceExportQueueTests {
    @Test func routesOnlyExportLinesAndAggregatesSamples() {
        var queue = VoiceExportQueue()
        #expect(queue.isEmpty)

        let line = queue.claimLine()
        #expect(line > VoiceExportQueue.baseLine)
        queue.begin(line: line)
        #expect(!queue.isEmpty)

        #expect(queue.handle(.audio(line: 1, samples: [0.5])) == nil)
        #expect(queue.handle(.audio(line: line, samples: [0.1, 0.2]))?.outcome == .buffered)
        #expect(queue.handle(.audio(line: line, samples: [0.3]))?.outcome == .buffered)
        #expect(queue.handle(.finished(line: line))?.outcome == .finished([0.1, 0.2, 0.3]))
        #expect(queue.isEmpty)
    }

    @Test func cancelAndDrainClearPendingLines() {
        var queue = VoiceExportQueue()
        let first = queue.claimLine()
        let second = queue.claimLine()
        queue.begin(line: first)
        queue.begin(line: second)

        let cancelled = queue.cancel(line: first)
        #expect(cancelled)
        #expect(queue.handle(.finished(line: first)) == nil)
        let drained = queue.drainAll()
        #expect(drained == [second])
        #expect(queue.isEmpty)
    }
}

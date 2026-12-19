import AVFoundation
import Foundation

public enum AudioExportError: LocalizedError, Equatable {
    case unsupportedFormat(String)
    case destinationIsDirectory
    case emptyAudio
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .unsupportedFormat(let ext):
            "Unsupported audio format '\(ext)'. Use \(ExportFormat.supportedList)."
        case .destinationIsDirectory:
            "Destination path is an existing directory."
        case .emptyAudio:
            "The voice produced no audio."
        case .failed(let reason):
            reason
        }
    }
}

public enum AudioExport {
    @concurrent
    public static func write(_ samples: [Float], sampleRate: Double, to url: URL) async throws {
        try writeSync(samples, sampleRate: sampleRate, to: url)
    }

    @concurrent
    public static func writeTemporaryDub(_ samples: [Float], sampleRate: Double) async throws -> URL {
        let dir = URL.temporaryDirectory.appending(path: "vocodr-dubs", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        pruneOldFiles(in: dir)
        let stamp = Int(Date().timeIntervalSince1970)
        let url = dir.appending(path: "vocodr-\(stamp)-\(UUID().uuidString.prefix(6)).m4a")
        try writeSync(samples, sampleRate: sampleRate, to: url)
        return url
    }

    public static func writeSync(_ samples: [Float], sampleRate: Double, to url: URL) throws {
        let ext = url.pathExtension.lowercased()
        guard let formatKind = ExportFormat(rawValue: ext) else {
            throw AudioExportError.unsupportedFormat(ext.isEmpty ? "(none)" : ".\(ext)")
        }
        guard !samples.isEmpty else { throw AudioExportError.emptyAudio }

        var isDir: ObjCBool = false
        let destPath = url.path(percentEncoded: false)
        let exists = FileManager.default.fileExists(atPath: destPath, isDirectory: &isDir)
        if exists, isDir.boolValue { throw AudioExportError.destinationIsDirectory }

        guard let pcmFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
            let buffer = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: AVAudioFrameCount(samples.count)),
            let channel = buffer.floatChannelData?[0]
        else { throw AudioExportError.failed("Could not allocate audio buffer.") }
        buffer.frameLength = buffer.frameCapacity
        channel.update(from: samples, count: samples.count)

        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let temp = dir.appending(path: ".\(UUID().uuidString).\(ext)")
        defer { try? FileManager.default.removeItem(at: temp) }

        do {
            let file: AVAudioFile
            switch formatKind {
            case .m4a:
                let settings: [String: Any] = [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: sampleRate,
                    AVNumberOfChannelsKey: 1,
                    AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
                ]
                file = try AVAudioFile(
                    forWriting: temp, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            case .wav:
                file = try AVAudioFile(forWriting: temp, settings: pcmFormat.settings)
            }
            try file.write(from: buffer)
            file.close()
        } catch {
            throw AudioExportError.failed("Could not write \(url.lastPathComponent): \(error.localizedDescription)")
        }

        if exists {
            _ = try FileManager.default.replaceItemAt(url, withItemAt: temp)
        } else {
            try FileManager.default.moveItem(at: temp, to: url)
        }
    }

    private static func pruneOldFiles(in dir: URL) {
        let cutoff = Date().addingTimeInterval(-3600)
        guard
            let items = try? FileManager.default.contentsOfDirectory(
                at: dir, includingPropertiesForKeys: [.contentModificationDateKey])
        else { return }
        for item in items {
            let modified = try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            if let modified, modified < cutoff { try? FileManager.default.removeItem(at: item) }
        }
    }
}

import AVFoundation
import VocodrCore

/// Feeds a file through the microphone's path, buffer by buffer, then transcribes it with the given
/// hearing model, or the picked one.
enum FileTranscription {
    @MainActor
    static func run(_ url: URL, hearing id: String?) async throws -> String {
        let catalog = try ModelLibrary.bundledCatalog()
        let preferences = Preferences()
        let pick = id ?? preferences.hearingModel
        guard let hearing = catalog.entry(pick), hearing.kind == .hearing,
            let vad = hearing.requires.compactMap(catalog.entry).first
        else { throw FileModeError.unknown(pick) }
        let file = try AVAudioFile(forReading: url)
        let sink = SampleSink()
        while file.framePosition < file.length,
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: MicrophoneCapture.bufferSize)
        {
            try file.read(into: buffer)
            sink.append(buffer)
        }
        return try await Transcriber.load(hearing, vad: vad).transcribe(sink.drain().samples)
            .message(marks: [], dictionary: preferences.dictionary).text
    }
}

enum FileModeError: Error {
    case unknown(String)
    case stopped(String)
}

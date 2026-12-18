import AVFoundation

/// Feeds a file through the microphone's path, buffer by buffer, then transcribes it.
enum FileTranscription {
    static func run(_ url: URL) async throws -> String {
        let file = try AVAudioFile(forReading: url)
        let sink = SampleSink()
        while file.framePosition < file.length,
            let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: Recorder.bufferSize)
        {
            try file.read(into: buffer)
            sink.append(buffer)
        }
        return try await Transcriber.load().transcribe(sink.drain())
    }
}

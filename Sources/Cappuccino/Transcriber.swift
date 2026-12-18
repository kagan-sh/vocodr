import FluidAudio

/// Parakeet TDT v3 behind Silero VAD. Takes 16 kHz mono samples; returns "" when nobody spoke.
actor Transcriber {
    private let asr: AsrManager
    private let vad: VadManager

    private init(asr: AsrManager, vad: VadManager) {
        self.asr = asr
        self.vad = vad
    }

    static func load() async throws -> Transcriber {
        let models = try await AsrModels.downloadAndLoad(version: .v3)
        let asr = AsrManager(config: .default)
        try await asr.loadModels(models)
        return Transcriber(asr: asr, vad: try await VadManager())
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        let segments = try await vad.segmentSpeech(samples)
        guard let first = segments.first, let last = segments.last else { return "" }
        let rate = ASRConstants.sampleRate
        let speech = Array(samples[first.startSample(sampleRate: rate)..<min(last.endSample(sampleRate: rate), samples.count)])
        guard speech.count >= ASRConstants.minimumRequiredSamples(forSampleRate: rate) else { return "" }
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        return try await asr.transcribe(speech, decoderState: &state).text
    }
}

@preconcurrency import CoreML
import FluidAudio
import VocodrCore

/// Parakeet TDT behind Silero VAD, loaded from the catalog's folders. Takes 16 kHz mono samples;
/// returns "" when nobody spoke. A cancelled call throws before it reaches Parakeet.
actor Transcriber {
    private let asr: AsrManager
    private let vad: VadManager

    private init(asr: AsrManager, vad: VadManager) {
        self.asr = asr
        self.vad = vad
    }

    static func load(_ hearing: CatalogEntry, vad: CatalogEntry) async throws -> Transcriber {
        let version: AsrModelVersion =
            switch hearing.engine {
            case .parakeetV2: .v2
            case .parakeetUltra: .ultra
            case .parakeetRedux: .redux
            case .parakeetV3, .sileroVAD, .kokoro, .caramel2, .qwen3TTS, .uv: .v3
            }
        // Redux's 2-bit encoder loads in 15 s on the Neural Engine (minutes the first time), 1 s on the GPU.
        let models = try AsrModels.loadLocal(
            from: ModelLibrary.folders.folder(of: hearing.id), version: version,
            encoderComputeUnits: version == .redux ? .cpuAndGPU : nil)
        let asr = AsrManager(config: .default)
        try await asr.loadModels(models)
        let configuration = MLModelConfiguration()
        configuration.computeUnits = VadConfig.default.computeUnits
        let vadModel = try MLModel(
            contentsOf: ModelLibrary.folders.folder(of: vad.id).appending(path: ModelNames.VAD.sileroVadFile),
            configuration: configuration
        )
        return Transcriber(asr: asr, vad: VadManager(vadModel: vadModel))
    }

    func transcribe(_ samples: [Float], dictionary: CustomDictionary) async throws -> String {
        dictionary.apply(to: try await transcribe(samples))
    }

    private func transcribe(_ samples: [Float]) async throws -> String {
        try Task.checkCancellation()
        let segments = try await vad.segmentSpeech(samples)
        guard let first = segments.first, let last = segments.last else { return "" }
        let rate = ASRConstants.sampleRate
        let speech = Array(
            samples[first.startSample(sampleRate: rate)..<min(last.endSample(sampleRate: rate), samples.count)])
        guard speech.count >= ASRConstants.minimumRequiredSamples(forSampleRate: rate) else { return "" }
        // A live reading that was cancelled stops here, so the take's final reading does not wait for it.
        try Task.checkCancellation()
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        return try await asr.transcribe(speech, decoderState: &state).text
    }

    func hasRecentSpeech(in samples: [Float], tailMilliseconds: Int = 350) async -> Bool {
        guard !samples.isEmpty else { return false }
        let segments = (try? await vad.segmentSpeech(samples)) ?? []
        guard let last = segments.last else { return false }
        let rate = ASRConstants.sampleRate
        let tailSamples = (tailMilliseconds * rate) / 1000
        return samples.count - last.endSample(sampleRate: rate) <= tailSamples
    }
}

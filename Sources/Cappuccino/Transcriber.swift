import CappuccinoCore
@preconcurrency import CoreML
import FluidAudio

/// Parakeet TDT behind Silero VAD, loaded from the catalog's folders. Takes 16 kHz mono samples;
/// returns "" when nobody spoke. A cancelled call throws before it reaches Parakeet.
actor Transcriber {
    private let asr: AsrManager
    private let vad: VadManager

    private init(asr: AsrManager, vad: VadManager) {
        self.asr = asr
        self.vad = vad
    }

    /// `vad` is the Silero part the hearing entry requires.
    static func load(_ hearing: CatalogEntry, vad: CatalogEntry) async throws -> Transcriber {
        let version: AsrModelVersion = hearing.engine == .parakeetV2 ? .v2 : .v3
        let models = try AsrModels.loadLocal(from: ModelLibrary.folder(of: hearing.id), version: version)
        let asr = AsrManager(config: .default)
        try await asr.loadModels(models)
        let configuration = MLModelConfiguration()
        configuration.computeUnits = VadConfig.default.computeUnits
        let vadModel = try MLModel(
            contentsOf: ModelLibrary.folder(of: vad.id).appending(path: ModelNames.VAD.sileroVadFile),
            configuration: configuration
        )
        return Transcriber(asr: asr, vad: VadManager(vadModel: vadModel))
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        let segments = try await vad.segmentSpeech(samples)
        guard let first = segments.first, let last = segments.last else { return "" }
        let rate = ASRConstants.sampleRate
        let speech = Array(samples[first.startSample(sampleRate: rate)..<min(last.endSample(sampleRate: rate), samples.count)])
        guard speech.count >= ASRConstants.minimumRequiredSamples(forSampleRate: rate) else { return "" }
        // A live reading that was cancelled stops here, so the take's final reading does not wait for it.
        try Task.checkCancellation()
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        return try await asr.transcribe(speech, decoderState: &state).text
    }
}

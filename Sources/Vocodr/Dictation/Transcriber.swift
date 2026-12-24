@preconcurrency import CoreML
import FluidAudio
import VocodrCore

protocol Transcribing: Sendable {
    func transcribe(_ samples: [Float]) async throws -> Transcript
    func hasRecentSpeech(in samples: [Float], tailMilliseconds: Int) async -> Bool
}

extension Transcribing {
    func hasRecentSpeech(in samples: [Float]) async -> Bool {
        await hasRecentSpeech(in: samples, tailMilliseconds: 350)
    }
}

extension Transcriber: Transcribing {}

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

    func transcribe(_ samples: [Float]) async throws -> Transcript {
        try Task.checkCancellation()
        let segments = try await vad.segmentSpeech(samples)
        guard let first = segments.first, let last = segments.last else { return Transcript(text: "", words: []) }
        let rate = ASRConstants.sampleRate
        let offset = first.startSample(sampleRate: rate)
        let end = min(last.endSample(sampleRate: rate), samples.count)
        let speech = offset == 0 && end == samples.count ? samples : Array(samples[offset..<end])
        guard speech.count >= ASRConstants.minimumRequiredSamples(forSampleRate: rate) else {
            return Transcript(text: "", words: [])
        }
        // A live reading that was cancelled stops here, so the take's final reading does not wait for it.
        try Task.checkCancellation()
        var state = TdtDecoderState.make(decoderLayers: await asr.decoderLayerCount)
        let result = try await asr.transcribe(speech, decoderState: &state)
        let words = buildWordTimings(from: result.tokenTimings ?? []).map {
            SpokenWord(
                text: $0.word,
                start: offset + Int(($0.startTime * Double(rate)).rounded()),
                end: offset + Int(($0.endTime * Double(rate)).rounded()))
        }
        return Transcript(text: result.text, words: words)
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

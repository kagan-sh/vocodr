import Foundation

public struct HexColor: Codable, Equatable, Hashable, Sendable {
    public static let palette: [HexColor] = [
        HexColor(rgb: 0xE57D3E),
        HexColor(rgb: 0x34B37E),
        HexColor(rgb: 0x5B9BF0),
        HexColor(rgb: 0xD9A441),
        HexColor(rgb: 0x9B7BF0),
        HexColor(rgb: 0xE06C88),
    ]

    public let rgb: UInt32

    public init(rgb: UInt32) {
        self.rgb = rgb & 0xFF_FFFF
    }

    public init?(parsing raw: String) {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("#") { trimmed.removeFirst() }
        guard trimmed.count == 6, trimmed.allSatisfy(\.isHexDigit), let value = UInt32(trimmed, radix: 16) else {
            return nil
        }
        self.rgb = value
    }

    public var hex: String {
        String(format: "#%06X", rgb)
    }

    public var liftedForDarkSurface: HexColor { lifted(toMinimum: 0.42) }
    public var liftedForHighContrast: HexColor { lifted(toMinimum: 0.68) }

    private func lifted(toMinimum floor: Double) -> HexColor {
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        let luma = 0.299 * r + 0.587 * g + 0.114 * b
        guard luma < floor else { return self }
        let lift = (floor - luma) / max(1.0 - luma, 0.001)
        let nr = UInt32(((r + (1.0 - r) * lift) * 255.0).rounded())
        let ng = UInt32(((g + (1.0 - g) * lift) * 255.0).rounded())
        let nb = UInt32(((b + (1.0 - b) * lift) * 255.0).rounded())
        return HexColor(rgb: (nr << 16) | (ng << 8) | nb)
    }

    public static func forSpeaker(_ name: String) -> HexColor {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in normalized.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return palette[Int(hash % UInt64(palette.count))]
    }
}

public struct SpeakerIdentity: Codable, Equatable, Hashable, Sendable {
    public let from: String?
    public let color: HexColor?

    public init(from: String? = nil, color: HexColor? = nil) {
        let trimmed = from?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.from = trimmed?.isEmpty == true ? nil : trimmed
        self.color = color
    }

    public var resolvedColor: HexColor? {
        color ?? from.map(HexColor.forSpeaker)
    }
}

public struct SpeakingState: Equatable, Sendable {
    public let speaker: SpeakerIdentity
    public let queued: Int

    public init(speaker: SpeakerIdentity = SpeakerIdentity(), queued: Int = 0) {
        self.speaker = speaker
        self.queued = max(queued, 0)
    }
}

public enum VoiceResolution: Equatable, Sendable {
    case active
    case speaker(String)
    case fallback(notice: String)

    public static func resolve(
        requested: String?,
        active: CatalogEntry?,
        catalog: Catalog,
        isReady: (CatalogEntry) -> Bool
    ) -> VoiceResolution {
        guard let requested, !requested.isEmpty, requested != active?.id else { return .active }
        let activeName = active?.name ?? "the active voice"
        guard let entry = catalog.entry(requested), entry.kind == .voice else {
            let installed = catalog.entries(of: .voice).filter(isReady).map(\.id).joined(separator: ", ")
            let suffix = installed.isEmpty ? "" : " Installed voices: \(installed)."
            return .fallback(notice: "Voice '\(requested)' is unknown; spoke with \(activeName) instead.\(suffix)")
        }
        guard isReady(entry) else {
            return .fallback(
                notice:
                    "Voice '\(requested)' (\(entry.name)) is not downloaded; spoke with \(activeName) instead. "
                    + "Ask the user if they want to download \(entry.name) in Settings > Models.")
        }
        if let active, entry.engine == active.engine {
            if entry.engine == .caramel2 || entry.engine == .qwen3TTS, let speaker = entry.speaker {
                return .speaker(speaker)
            }
            return .fallback(
                notice:
                    "Voice '\(requested)' (\(entry.name)) cannot switch speakers inline on \(activeName); "
                    + "spoke with \(activeName) instead.")
        }
        return .fallback(
            notice:
                "Voice '\(requested)' (\(entry.name)) uses a different engine than \(activeName); "
                + "spoke with \(activeName) instead.")
    }
}

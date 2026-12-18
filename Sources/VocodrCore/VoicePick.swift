/// Which voice speaks: the person's pick when it is ready, else a downloaded native voice,
/// because a native voice needs no Python and so has the fewest ways to fail.
public enum VoicePick: Equatable, Sendable {
    case picked(String)
    case fallback(String, missing: String)
    case none(missing: String)

    public static func choose(preferred: String, catalog: Catalog, isReady: (CatalogEntry) -> Bool) -> VoicePick {
        if let entry = catalog.entry(preferred), entry.kind == .voice, isReady(entry) {
            return .picked(entry.id)
        }
        let native = catalog.entries(of: .voice).first { $0.engine == .kokoro && isReady($0) }
        return native.map { .fallback($0.id, missing: preferred) } ?? .none(missing: preferred)
    }

    public var speaking: String? {
        switch self {
        case .picked(let id), .fallback(let id, _): id
        case .none: nil
        }
    }
}

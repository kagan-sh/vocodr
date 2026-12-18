import Foundation

/// Every model Vocodr can download, from `Resources/catalog.json`. Each file is pinned to a
/// Hugging Face commit and a sha256, so nothing is ever fetched from a moving branch.
public struct Catalog: Decodable, Sendable {
    public let models: [CatalogEntry]

    public static func decode(_ data: Data) throws(CatalogError) -> Catalog {
        let catalog: Catalog
        do {
            catalog = try JSONDecoder().decode(Catalog.self, from: data)
        } catch {
            throw .unreadable(String(describing: error))
        }
        try catalog.validate()
        return catalog
    }

    public func entry(_ id: String) -> CatalogEntry? {
        models.first { $0.id == id }
    }

    public func entries(of kind: CatalogEntry.Kind) -> [CatalogEntry] {
        models.filter { $0.kind == kind }
    }

    /// The entry and every part it needs, parts first.
    public func closure(of entry: CatalogEntry) -> [CatalogEntry] {
        entry.requires.compactMap(self.entry) + [entry]
    }

    /// The part of the entry's engine that it requires, whose weights its speakers share; or the entry.
    public func weights(of entry: CatalogEntry) -> CatalogEntry {
        entry.requires.compactMap(self.entry).first { $0.engine == entry.engine } ?? entry
    }

    public func environment(of entry: CatalogEntry) -> CatalogEntry? {
        entry.requires.compactMap(self.entry).first { $0.engine == .uv }
    }

    private func validate() throws(CatalogError) {
        var seen = Set<String>()
        for entry in models {
            guard seen.insert(entry.id).inserted else { throw .invalid(entry.id, "the id is used twice") }
            try entry.validate()
            for id in entry.requires {
                guard let part = self.entry(id), part.kind == .part else {
                    throw .invalid(entry.id, "requires \(id), which is not a part in the catalog")
                }
            }
            if entry.sources.isEmpty, entry.engine != .uv, weights(of: entry) == entry {
                throw .invalid(entry.id, "it has no files and requires no \(entry.engine.rawValue) weights")
            }
        }
    }
}

public struct CatalogEntry: Decodable, Sendable, Identifiable, Equatable {
    public enum Kind: String, Decodable, Sendable {
        case hearing
        case voice
        /// Needed by other entries and never picked on its own: downloaded with them, removed with the last of them.
        case part
    }

    public enum Engine: String, Decodable, Sendable {
        case parakeetV3 = "parakeet-v3"
        case parakeetV2 = "parakeet-v2"
        case parakeetUltra = "parakeet-ultra"
        case parakeetRedux = "parakeet-redux"
        case sileroVAD = "silero-vad"
        case kokoro
        case caramel2 = "caramel-2"
        case qwen3TTS = "qwen3-tts"
        /// The helper's Python environment, installed by uv from the bundled lock file.
        case uv
    }

    public let id: String
    public let kind: Kind
    public let name: String
    public let description: String
    public let languages: [String]
    public let license: String
    public let engine: Engine
    /// Bytes of its own files on disk; a speaker on shared weights has none.
    public let size: Int64
    public let sources: [Source]
    public let requires: [String]
    public let speaker: String?
    /// Caramel-2 trades speed for quality in flow steps; other voices have no such knob.
    public let qualitySteps: Bool

    public var files: [(source: Source, file: PinnedFile)] {
        sources.flatMap { source in source.files.map { (source, $0) } }
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, name, description, languages, license, engine, size, sources, requires, speaker, qualitySteps
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        kind = try container.decode(Kind.self, forKey: .kind)
        name = try container.decode(String.self, forKey: .name)
        description = try container.decode(String.self, forKey: .description)
        languages = try container.decode([String].self, forKey: .languages)
        license = try container.decode(String.self, forKey: .license)
        engine = try container.decode(Engine.self, forKey: .engine)
        size = try container.decode(Int64.self, forKey: .size)
        sources = try container.decode([Source].self, forKey: .sources)
        requires = try container.decodeIfPresent([String].self, forKey: .requires) ?? []
        speaker = try container.decodeIfPresent(String.self, forKey: .speaker)
        qualitySteps = try container.decodeIfPresent(Bool.self, forKey: .qualitySteps) ?? false
    }

    public static func == (lhs: CatalogEntry, rhs: CatalogEntry) -> Bool {
        lhs.id == rhs.id
    }

    fileprivate func validate() throws(CatalogError) {
        guard id.allSatisfy({ $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-") }), !id.isEmpty else {
            throw .invalid(id, "an id is lowercase letters, digits and dashes")
        }
        switch engine {
        case .uv:
            guard sources.isEmpty else { throw .invalid(id, "the uv environment is not downloaded from a repo") }
            guard size > 0 else { throw .invalid(id, "the size must be positive") }
        case .parakeetV3, .parakeetV2, .parakeetUltra, .parakeetRedux, .sileroVAD, .kokoro, .caramel2, .qwen3TTS:
            guard !sources.isEmpty || kind == .voice else { throw .invalid(id, "it has no files") }
            let total = sources.reduce(0) { $0 + $1.files.reduce(0) { $0 + $1.size } }
            guard total == size else { throw .invalid(id, "the size \(size) is not the sum of its files, \(total)") }
        }
        if kind == .voice, speaker == nil { throw .invalid(id, "a voice names its speaker") }
        for source in sources {
            try source.validate(in: id)
        }
    }
}

public struct Source: Decodable, Sendable {
    public let repo: String
    public let revision: String
    /// Where the files go inside the entry's folder; their repo paths follow it.
    public let folder: String?
    public let files: [PinnedFile]

    /// Where the file lives inside its entry's folder.
    public func localPath(of file: PinnedFile) -> String {
        folder.map { "\($0)/\(file.path)" } ?? file.path
    }

    public func url(of file: PinnedFile) -> URL {
        // the bundled catalog's repos are owner/name and revisions 40 hex digits: the URL always parses
        // swift-format-ignore: NeverForceUnwrap
        URL(string: "https://huggingface.co/\(repo)/resolve/\(revision)/")!.appending(path: file.path)
    }

    fileprivate func validate(in id: String) throws(CatalogError) {
        guard revision.count == 40, revision.allSatisfy(\.isHexDigit) else {
            throw .invalid(id, "\(repo) is not pinned to a full commit")
        }
        guard !files.isEmpty else { throw .invalid(id, "\(repo) lists no files") }
        for path in files.map(\.path) + [folder].compactMap(\.self) where !Self.isSafe(path) {
            throw .invalid(id, "\(path) leaves the model folder")
        }
        for file in files where file.sha256.count != 64 || !file.sha256.allSatisfy(\.isHexDigit) || file.size < 0 {
            throw .invalid(id, "\(file.path) has no sha256")
        }
    }

    private static func isSafe(_ path: String) -> Bool {
        !path.isEmpty && !path.hasPrefix("/") && !path.split(separator: "/").contains("..")
    }
}

public struct PinnedFile: Decodable, Sendable, Equatable {
    public let path: String
    public let size: Int64
    public let sha256: String
}

public enum CatalogError: Error, Equatable {
    case unreadable(String)
    case invalid(String, String)
}

import Foundation

/// Every model Cappuccino can download, from `Resources/catalog.json`. Each file is pinned to a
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
        case sileroVAD = "silero-vad"
        case kokoro
        /// A voice the Python helper loads by this entry's id.
        case helper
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
    /// Bytes on disk.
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
        guard size > 0 else { throw .invalid(id, "the size must be positive") }
        switch engine {
        case .uv:
            guard sources.isEmpty else { throw .invalid(id, "the uv environment is not downloaded from a repo") }
        case .parakeetV3, .parakeetV2, .sileroVAD, .kokoro, .helper:
            guard !sources.isEmpty else { throw .invalid(id, "it has no files") }
            let total = sources.reduce(0) { $0 + $1.files.reduce(0) { $0 + $1.size } }
            guard total == size else { throw .invalid(id, "the size \(size) is not the sum of its files, \(total)") }
        }
        if engine == .kokoro, speaker == nil { throw .invalid(id, "a Kokoro voice names its speaker") }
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

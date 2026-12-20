import Foundation
import Testing
import VocodrCore

/// A small catalog: one hearing model, two voices (one native, one on the helper), two parts.
enum Fixture {
    static let sha = String(repeating: "a", count: 64)
    static let commit = String(repeating: "b", count: 40)

    /// A voice names `speaker` unless it is nil; an entry with `size` 0 has no files.
    static func entry(
        _ id: String, kind: String, engine: String, size: Int = 10, requires: [String] = [], speaker: String? = "s",
        revision: String = commit, path: String = "model.bin", sha256: String = sha
    ) -> String {
        let sources =
            engine == "uv" || size == 0
            ? "[]"
            : """
            [{"repo": "owner/\(id)", "revision": "\(revision)", "files": [{"path": "\(path)", "size": \(size), "sha256": "\(sha256)"}]}]
            """
        let named = kind == "voice" ? speaker.map { #", "speaker": "\#($0)""# } ?? "" : ""
        return """
            {"id": "\(id)", "kind": "\(kind)", "name": "\(id)", "description": "d", "languages": ["en"], "license": "MIT",
             "engine": "\(engine)", "size": \(size), "requires": \(requires), "sources": \(sources)\(named)}
            """
    }

    static func catalog(_ entries: [String]) throws(CatalogError) -> Catalog {
        try Catalog.decode(Data(#"{"schema": 1, "models": [\#(entries.joined(separator: ","))]}"#.utf8))
    }

    static let standard = [
        entry("hear", kind: "hearing", engine: "parakeet-v3", requires: ["vad"]),
        entry("vad", kind: "part", engine: "silero-vad"),
        entry("caramel", kind: "voice", engine: "caramel-2", requires: ["env"]),
        entry("env", kind: "part", engine: "uv"),
        entry("kokoro", kind: "voice", engine: "kokoro", speaker: "af_heart"),
    ]

    /// Two speakers on one set of weights, beside the standard catalog.
    static let shared =
        standard + [
            entry("weights", kind: "part", engine: "qwen3-tts"),
            entry("ryan", kind: "voice", engine: "qwen3-tts", size: 0, requires: ["env", "weights"], speaker: "ryan"),
            entry(
                "aiden", kind: "voice", engine: "qwen3-tts", size: 0, requires: ["env", "weights"], speaker: "aiden"),
        ]
}

struct CatalogTests {
    @Test func readsEntriesAndTheirParts() throws {
        let catalog = try Fixture.catalog(Fixture.standard)
        let caramel = try #require(catalog.entry("caramel"))
        #expect(caramel.kind == .voice)
        #expect(caramel.engine == .caramel2)
        #expect(catalog.closure(of: caramel).map(\.id) == ["env", "caramel"])
        #expect(catalog.entries(of: .voice).map(\.id) == ["caramel", "kokoro"])
        #expect(catalog.entry("kokoro")?.speaker == "af_heart")
        let file = try #require(catalog.entry("hear")?.files.first)
        #expect(
            catalog.entry("hear")?.sources.first?.url(of: file.file).absoluteString
                == "https://huggingface.co/owner/hear/resolve/\(Fixture.commit)/model.bin")
    }

    @Test(arguments: [
        ("a branch, not a commit", Fixture.entry("x", kind: "voice", engine: "caramel-2", revision: "main")),
        ("a short hash", Fixture.entry("x", kind: "voice", engine: "caramel-2", sha256: "abc")),
        ("a path out of the folder", Fixture.entry("x", kind: "voice", engine: "caramel-2", path: "../evil")),
        ("an absolute path", Fixture.entry("x", kind: "voice", engine: "caramel-2", path: "/etc/passwd")),
        (
            "a size that is not the sum",
            Fixture.entry("x", kind: "voice", engine: "caramel-2", size: 10).replacingOccurrences(
                of: #""size": 10, "requires""#, with: #""size": 11, "requires""#)
        ),
        ("an unknown part", Fixture.entry("x", kind: "voice", engine: "caramel-2", requires: ["nope"])),
        ("a voice as a part", Fixture.entry("x", kind: "voice", engine: "caramel-2", requires: ["kokoro"])),
        ("a voice with no speaker", Fixture.entry("x", kind: "voice", engine: "kokoro", speaker: nil)),
        ("a reused id", Fixture.entry("kokoro", kind: "voice", engine: "caramel-2")),
        (
            "a speaker with no weights",
            Fixture.entry("x", kind: "voice", engine: "qwen3-tts", size: 0, requires: ["env"])
        ),
        (
            "a speaker on another engine's weights",
            Fixture.entry("x", kind: "voice", engine: "caramel-2", size: 0, requires: ["weights"])
        ),
        ("a part with no files", Fixture.entry("x", kind: "part", engine: "qwen3-tts", size: 0)),
        ("a hearing model with no files", Fixture.entry("x", kind: "hearing", engine: "parakeet-v3", size: 0)),
    ])
    func refuses(_ reason: String, _ entry: String) {
        #expect(throws: CatalogError.self, "\(reason)") { try Fixture.catalog(Fixture.shared + [entry]) }
    }

    @Test func aSpeakerReadsTheSharedWeightsAndTheHelperFromItsParts() throws {
        let catalog = try Fixture.catalog(Fixture.shared)
        let aiden = try #require(catalog.entry("aiden"))
        #expect(aiden.files.isEmpty)
        #expect(catalog.weights(of: aiden).id == "weights")
        #expect(catalog.environment(of: aiden)?.id == "env")
        #expect(catalog.closure(of: aiden).map(\.id) == ["env", "weights", "aiden"])
        let hearing = try #require(catalog.entry("hear"))
        #expect(catalog.weights(of: hearing) == hearing, "Silero is a part of another engine, not its weights")
        #expect(catalog.environment(of: hearing) == nil)
    }

    @Test func refusesBrokenJSON() {
        #expect(throws: CatalogError.self) { try Catalog.decode(Data("{".utf8)) }
    }

    @Test func theShippedCatalogIsValid() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../../Resources/catalog.json").standardized
        let catalog = try Catalog.decode(try Data(contentsOf: url))
        #expect(catalog.entry("parakeet-tdt-v3")?.kind == .hearing)
        #expect(catalog.entry("caramel-2-male")?.qualitySteps == true)
        #expect(catalog.entries(of: .voice).contains { $0.engine == .kokoro })
        for voice in catalog.entries(of: .voice) {
            #expect(catalog.weights(of: voice).files.isEmpty == false, "\(voice.id) has weights to speak with")
        }
    }
}

struct FileHashTests {
    let url = URL.temporaryDirectory.appending(path: "FileHashTests-\(UUID().uuidString)")

    @Test func matchesTheRightHashAndRefusesAWrongOne() throws {
        try Data("hello".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let hello = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        #expect(try FileHash.sha256(of: url) == hello)
        #expect(FileHash.matches(url, PinnedFileFixture.make(sha256: hello)))
        #expect(!FileHash.matches(url, PinnedFileFixture.make(sha256: String(repeating: "0", count: 64))))
    }

    @Test func aWrongPinnedSizeDoesNotMatchEvenWithTheRightHash() throws {
        try Data("hello".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let hello = "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824"
        let json = #"{"path": "f", "size": 4, "sha256": "\#(hello)"}"#
        let pin = try JSONDecoder().decode(PinnedFile.self, from: Data(json.utf8))
        #expect(!FileHash.matches(url, pin))
    }

    @Test func aMissingFileDoesNotMatch() {
        #expect(!FileHash.matches(url, PinnedFileFixture.make(sha256: Fixture.sha)))
    }
}

enum PinnedFileFixture {
    static func make(sha256: String) -> PinnedFile {
        let json = #"{"path": "f", "size": 5, "sha256": "\#(sha256)"}"#
        return try! JSONDecoder().decode(PinnedFile.self, from: Data(json.utf8))
    }
}

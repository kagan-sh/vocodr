import CappuccinoCore
import Foundation
import Testing

/// A small catalog: one hearing model, two voices (one native, one on the helper), two parts.
enum Fixture {
    static let sha = String(repeating: "a", count: 64)
    static let commit = String(repeating: "b", count: 40)

    static func entry(
        _ id: String, kind: String, engine: String, size: Int = 10, requires: [String] = [], extra: String = "",
        revision: String = commit, path: String = "model.bin", sha256: String = sha
    ) -> String {
        let sources = engine == "uv" ? "[]" : """
            [{"repo": "owner/\(id)", "revision": "\(revision)", "files": [{"path": "\(path)", "size": \(size), "sha256": "\(sha256)"}]}]
            """
        return """
            {"id": "\(id)", "kind": "\(kind)", "name": "\(id)", "description": "d", "languages": ["en"], "license": "MIT",
             "engine": "\(engine)", "size": \(size), "requires": \(requires), "sources": \(sources)\(extra)}
            """
    }

    static func catalog(_ entries: [String]) throws(CatalogError) -> Catalog {
        try Catalog.decode(Data(#"{"schema": 1, "models": [\#(entries.joined(separator: ","))]}"#.utf8))
    }

    static let standard = [
        entry("hear", kind: "hearing", engine: "parakeet-v3", requires: ["vad"]),
        entry("vad", kind: "part", engine: "silero-vad"),
        entry("caramel", kind: "voice", engine: "helper", requires: ["env"]),
        entry("env", kind: "part", engine: "uv"),
        entry("kokoro", kind: "voice", engine: "kokoro", extra: #", "speaker": "af_heart""#),
    ]
}

struct CatalogTests {
    @Test func readsEntriesAndTheirParts() throws {
        let catalog = try Fixture.catalog(Fixture.standard)
        let caramel = try #require(catalog.entry("caramel"))
        #expect(caramel.kind == .voice)
        #expect(caramel.engine == .helper)
        #expect(catalog.closure(of: caramel).map(\.id) == ["env", "caramel"])
        #expect(catalog.entries(of: .voice).map(\.id) == ["caramel", "kokoro"])
        #expect(catalog.entry("kokoro")?.speaker == "af_heart")
        let file = try #require(catalog.entry("hear")?.files.first)
        #expect(catalog.entry("hear")?.sources.first?.url(of: file.file).absoluteString
            == "https://huggingface.co/owner/hear/resolve/\(Fixture.commit)/model.bin")
    }

    @Test(arguments: [
        ("a branch, not a commit", Fixture.entry("x", kind: "voice", engine: "helper", revision: "main")),
        ("a short hash", Fixture.entry("x", kind: "voice", engine: "helper", sha256: "abc")),
        ("a path out of the folder", Fixture.entry("x", kind: "voice", engine: "helper", path: "../evil")),
        ("an absolute path", Fixture.entry("x", kind: "voice", engine: "helper", path: "/etc/passwd")),
        ("a size that is not the sum", Fixture.entry("x", kind: "voice", engine: "helper", size: 10, extra: "").replacingOccurrences(of: #""size": 10, "requires""#, with: #""size": 11, "requires""#)),
        ("an unknown part", Fixture.entry("x", kind: "voice", engine: "helper", requires: ["nope"])),
        ("a voice as a part", Fixture.entry("x", kind: "voice", engine: "helper", requires: ["kokoro"])),
        ("a Kokoro voice with no speaker", Fixture.entry("x", kind: "voice", engine: "kokoro")),
        ("a reused id", Fixture.entry("kokoro", kind: "voice", engine: "helper")),
    ])
    func refuses(_ reason: String, _ entry: String) {
        #expect(throws: CatalogError.self, "\(reason)") { try Fixture.catalog(Fixture.standard + [entry]) }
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

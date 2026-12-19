import CryptoKit
import Foundation
import Testing
import VocodrCore

/// `UV.install` against a local server that serves a small archive shaped like Astral's release.
struct UVInstallTests {
    private let folder: ScratchFolder
    private let archive: Data
    private var support: URL { folder.url.appending(path: "support", directoryHint: .isDirectory) }

    init() async throws {
        folder = try ScratchFolder()
        let staged = folder.url.appending(path: "stage/uv-aarch64-apple-darwin")
        try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)
        FileManager.default.createFile(
            atPath: staged.appending(path: "uv").path(percentEncoded: false), contents: Data("#!/bin/sh\n".utf8),
            attributes: [.posixPermissions: 0o755])
        let tarball = folder.url.appending(path: "uv.tar.gz")
        let status = try await ChildProcess.run(
            URL(filePath: "/usr/bin/tar"),
            [
                "-czf", tarball.path(percentEncoded: false), "-C",
                folder.url.appending(path: "stage").path(percentEncoded: false), "uv-aarch64-apple-darwin",
            ])
        #expect(status == 0)
        archive = try Data(contentsOf: tarball)
    }

    private func pinned(sha256: String) throws -> PinnedFile {
        let json = #"{"path": "uv.tar.gz", "size": \#(archive.count), "sha256": "\#(sha256)"}"#
        return try JSONDecoder().decode(PinnedFile.self, from: Data(json.utf8))
    }

    private var installed: Bool {
        FileManager.default.isExecutableFile(atPath: UV.ownCopy(in: support).path(percentEncoded: false))
    }

    @Test func installsUVWhenTheChecksumMatches() async throws {
        let server = try FixtureServer(body: archive)
        let sha256 = SHA256.hash(data: archive).map { String(format: "%02x", $0) }.joined()
        try await UV.install(try pinned(sha256: sha256), from: server.url, in: support) { _ in }
        #expect(installed)
        #expect(UV.find(support: support, home: folder.url) == UV.ownCopy(in: support))
        #expect(!FileManager.default.fileExists(atPath: support.appending(path: "uv-download").path()))
    }

    @Test func refusesAnArchiveThatDoesNotMatchItsChecksum() async throws {
        let server = try FixtureServer(body: archive)
        await #expect(throws: ModelFetchError.badHash("uv.tar.gz")) {
            try await UV.install(try pinned(sha256: String(repeating: "0", count: 64)), from: server.url, in: support) {
                _ in
            }
        }
        #expect(!installed)
        #expect(!FileManager.default.fileExists(atPath: support.appending(path: "uv-download/unpacked").path()))
    }
}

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

    private static let script = Data("#!/bin/sh\n".utf8)

    private static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func pin(_ path: String, size: Int, sha256: String) throws -> PinnedFile {
        let json = #"{"path": "\#(path)", "size": \#(size), "sha256": "\#(sha256)"}"#
        return try JSONDecoder().decode(PinnedFile.self, from: Data(json.utf8))
    }

    private func install(archiveSHA256: String? = nil, binarySHA256: String? = nil) async throws {
        let server = try FixtureServer(body: archive)
        try await UV.install(
            try Self.pin("uv.tar.gz", size: archive.count, sha256: archiveSHA256 ?? Self.sha256(archive)),
            binary: try Self.pin("uv", size: Self.script.count, sha256: binarySHA256 ?? Self.sha256(Self.script)),
            from: server.url, in: support
        ) { _ in }
    }

    private var installed: Bool {
        FileManager.default.fileExists(atPath: UV.ownCopy(in: support).path(percentEncoded: false))
    }

    private var leftovers: Bool {
        FileManager.default.fileExists(atPath: support.appending(path: "uv-download/unpacked").path())
    }

    @Test func installsAReadOnlyUVWhenBothChecksumsMatch() async throws {
        try await install()
        let own = UV.ownCopy(in: support)
        let mode = try FileManager.default.attributesOfItem(atPath: own.path())[.posixPermissions] as? NSNumber
        #expect(mode?.intValue == 0o555)
        let pin = try Self.pin("uv", size: Self.script.count, sha256: Self.sha256(Self.script))
        #expect(UV.find(support: support, binary: pin, fallbacks: []) == own)
        #expect(!FileManager.default.fileExists(atPath: support.appending(path: "uv-download").path()))
    }

    @Test func refusesAnArchiveThatDoesNotMatchItsChecksum() async throws {
        await #expect(throws: ModelFetchError.badHash("uv.tar.gz")) {
            try await install(archiveSHA256: String(repeating: "0", count: 64))
        }
        #expect(!installed)
        #expect(!leftovers)
    }

    @Test func refusesABinaryThatDoesNotMatchItsChecksum() async throws {
        await #expect(throws: UVInstallError.badBinary) {
            try await install(binarySHA256: String(repeating: "0", count: 64))
        }
        #expect(!installed)
        #expect(!leftovers)
    }
}

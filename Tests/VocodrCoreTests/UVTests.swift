import CryptoKit
import Foundation
import Testing
import VocodrCore

struct UVTests {
    private static let script = Data("#!/bin/sh\n".utf8)

    private let root = FileManager.default.temporaryDirectory.appending(path: "vocodr-uv-\(UUID().uuidString)")
    private var support: URL { root.appending(path: "support", directoryHint: .isDirectory) }

    private static func pin(_ data: Data) throws -> PinnedFile {
        let sha256 = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let json = #"{"path": "uv", "size": \#(data.count), "sha256": "\#(sha256)"}"#
        return try JSONDecoder().decode(PinnedFile.self, from: Data(json.utf8))
    }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? FileManager.default.removeItem(at: url)
        FileManager.default.createFile(
            atPath: url.path(percentEncoded: false), contents: data, attributes: [.posixPermissions: 0o755])
    }

    @Test func looksOnlyInRootPlacesBesideItsOwnCopy() {
        #expect(
            UV.systemCandidates.map { $0.path(percentEncoded: false) } == ["/opt/homebrew/bin/uv", "/usr/local/bin/uv"])
        #expect(UV.ownCopy(in: URL(filePath: "/support/")).path(percentEncoded: false) == "/support/uv/uv")
    }

    @Test func usesItsOwnCopyOnlyWhileItMatchesThePin() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let own = UV.ownCopy(in: support)
        try write(Self.script, to: own)
        let trusted = URL(filePath: "/usr/bin/true")
        #expect(UV.find(support: support, binary: try Self.pin(Self.script), system: [trusted]) == own)
        try write(Data("#!/bin/sh\necho swapped\n".utf8), to: own)
        #expect(UV.find(support: support, binary: try Self.pin(Self.script), system: [trusted]) == trusted)
        #expect(UV.find(support: support, binary: try Self.pin(Self.script), system: []) == nil)
    }

    @Test func refusesAUVTheUserCouldRewrite() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let userOwned = root.appending(path: "bin/uv")
        try write(Self.script, to: userOwned)
        #expect(!UV.isOwnedByRoot(userOwned))
        #expect(UV.isOwnedByRoot(URL(filePath: "/usr/bin/true")))
        #expect(UV.find(support: support, binary: try Self.pin(Self.script), system: [userOwned]) == nil)
    }

    @Test func archiveAndBinaryArePinnedToOneRelease() {
        for file in [UV.archive, UV.binary] {
            #expect(file.sha256.count == 64 && file.sha256.allSatisfy(\.isHexDigit))
            #expect(file.size > 0)
        }
        #expect(
            UV.archiveURL.absoluteString
                == "https://github.com/astral-sh/uv/releases/download/\(UV.version)/uv-aarch64-apple-darwin.tar.gz")
    }
}

import Foundation
import Testing
import VocodrCore

struct UVTests {
    @Test func looksInVocodrsOwnCopyFirst() {
        let support = URL(filePath: "/support", directoryHint: .isDirectory)
        let home = URL(filePath: "/home", directoryHint: .isDirectory)
        #expect(
            UV.candidates(support: support, home: home).map { $0.path(percentEncoded: false) } == [
                "/support/uv/uv", "/opt/homebrew/bin/uv", "/usr/local/bin/uv", "/home/.local/bin/uv",
                "/home/.cargo/bin/uv",
            ])
    }

    @Test func findsTheOwnCopyBeforeOneInHome() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "vocodr-uv-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let support = root.appending(path: "support", directoryHint: .isDirectory)
        let home = root.appending(path: "home", directoryHint: .isDirectory)
        let own = UV.ownCopy(in: support)
        let inHome = home.appending(path: ".local/bin/uv")
        #expect(UV.find(support: support, home: home) != own)
        for uv in [own, inHome] {
            try FileManager.default.createDirectory(
                at: uv.deletingLastPathComponent(), withIntermediateDirectories: true)
            FileManager.default.createFile(
                atPath: uv.path(percentEncoded: false), contents: Data("#!/bin/sh\n".utf8),
                attributes: [.posixPermissions: 0o755])
        }
        #expect(UV.find(support: support, home: home) == own)
    }

    @Test func archiveIsPinnedToOneRelease() {
        #expect(UV.archive.sha256.count == 64 && UV.archive.sha256.allSatisfy(\.isHexDigit))
        #expect(UV.archive.size > 0)
        #expect(
            UV.archiveURL.absoluteString
                == "https://github.com/astral-sh/uv/releases/download/\(UV.version)/uv-aarch64-apple-darwin.tar.gz")
    }
}

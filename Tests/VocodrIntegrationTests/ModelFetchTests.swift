import CryptoKit
import Foundation
import Synchronization
import Testing
import VocodrCore

/// `ModelFetch` against a local server: the download, its resume and its checksum.
struct ModelFetchTests {
    private static let body = Data((0..<65_536).map { UInt8($0 % 251) })
    private static let sha256 = SHA256.hash(data: body).map { String(format: "%02x", $0) }.joined()

    private let folder: ScratchFolder
    private var destination: URL { folder.url.appending(path: "models/kokoro/model.bin") }
    private var partial: URL { destination.appendingPathExtension("partial") }

    init() throws {
        folder = try ScratchFolder()
    }

    private func pinned(sha256: String = Self.sha256) throws -> PinnedFile {
        let json = #"{"path": "model.bin", "size": \#(Self.body.count), "sha256": "\#(sha256)"}"#
        return try JSONDecoder().decode(PinnedFile.self, from: Data(json.utf8))
    }

    private func fetch(from server: FixtureServer, sha256: String = Self.sha256) async throws -> [Int64] {
        let reports = Mutex<[Int64]>([])
        try await ModelFetch.fetch(try pinned(sha256: sha256), from: server.url, to: destination) { bytes in
            reports.withLock { $0.append(bytes) }
        }
        return reports.withLock { $0 }
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    @Test func downloadsAndChecksTheFile() async throws {
        let server = try FixtureServer(body: Self.body)
        let reports = try await fetch(from: server)
        #expect(try Data(contentsOf: destination) == Self.body)
        #expect(!exists(partial))
        #expect(reports.last == Int64(Self.body.count))
        #expect(server.requestedRanges == ["bytes=0-"])
    }

    @Test func resumesWhereAPartialFileStopped() async throws {
        let server = try FixtureServer(body: Self.body)
        try FileManager.default.createDirectory(
            at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.body.prefix(1_000).write(to: partial)
        let reports = try await fetch(from: server)
        #expect(try Data(contentsOf: destination) == Self.body)
        #expect(reports.first == 1_000)
        #expect(server.requestedRanges == ["bytes=1000-"])
    }

    @Test func startsOverWhenTheServerSendsTheWholeFile() async throws {
        let server = try FixtureServer(body: Self.body, behaviour: .ignoresRanges)
        try FileManager.default.createDirectory(
            at: partial.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 0xFF, count: 1_000).write(to: partial)
        _ = try await fetch(from: server)
        #expect(try Data(contentsOf: destination) == Self.body)
    }

    @Test(.timeLimit(.minutes(1)))
    func aDroppedConnectionResumes() async throws {
        let server = try FixtureServer(body: Self.body, behaviour: .dropsFirstAfter(bytes: 4_096))
        _ = try await fetch(from: server)
        #expect(try Data(contentsOf: destination) == Self.body)
        #expect(server.requestedRanges == ["bytes=0-", "bytes=4096-"])
    }

    @Test func aWrongChecksumDeletesTheDownload() async throws {
        let server = try FixtureServer(body: Self.body)
        await #expect(throws: ModelFetchError.badHash("model.bin")) {
            _ = try await fetch(from: server, sha256: String(repeating: "0", count: 64))
        }
        #expect(!exists(destination))
        #expect(!exists(partial))
    }

    @Test func aServerSendingMoreThanThePinnedSizeIsCutOff() async throws {
        let server = try FixtureServer(body: Self.body + Data(count: 4 * Self.body.count))
        let reports = Mutex<[Int64]>([])
        await #expect(throws: ModelFetchError.badHash("model.bin")) {
            try await ModelFetch.fetch(try pinned(), from: server.url, to: destination) { bytes in
                reports.withLock { $0.append(bytes) }
            }
        }
        #expect(reports.withLock { $0 }.allSatisfy { $0 <= Self.body.count })
        #expect(!exists(destination))
        #expect(!exists(partial))
    }

    @Test func aMissingFileFailsWithoutRetrying() async throws {
        let server = try FixtureServer(body: Self.body, behaviour: .answers(status: 404))
        await #expect(throws: ModelFetchError.http(404, "model.bin")) { _ = try await fetch(from: server) }
        #expect(server.requestedRanges.count == 1)
        #expect(!exists(destination))
    }

    @Test func aCancelledDownloadDoesNotFinish() async throws {
        let server = try FixtureServer(body: Self.body)
        let pin = try pinned()
        let target = destination
        let download = Task {
            try await ModelFetch.fetch(pin, from: server.url, to: target) { bytes in
                if bytes == Int64(Self.body.count) { withUnsafeCurrentTask { $0?.cancel() } }
            }
        }
        await #expect(throws: CancellationError.self) { try await download.value }
        #expect(!exists(target))
    }
}

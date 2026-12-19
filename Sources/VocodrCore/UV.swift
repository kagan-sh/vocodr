import Foundation

public enum UVInstallError: LocalizedError, Equatable {
    case unpack(Int32)

    public var errorDescription: String? {
        switch self {
        case .unpack(let status): "The uv download did not unpack (tar exit \(status))."
        }
    }
}

/// uv, which installs the voice helper's Python env. When the Mac has none, Vocodr keeps its own copy
/// from Astral's release, pinned by version and sha256 like the models; no installer script runs.
public enum UV {
    public static let version = "0.14.0"
    public static let archive = PinnedFile(
        path: "uv-aarch64-apple-darwin.tar.gz", size: 14_761_448,
        sha256: "9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1")
    // a fixed https URL with a plain version: it always parses
    // swift-format-ignore: NeverForceUnwrap
    public static let archiveURL = URL(string: "https://github.com/astral-sh/uv/releases/download/\(version)/")!
        .appending(path: archive.path)

    public static func ownCopy(in support: URL) -> URL {
        support.appending(path: "uv/uv")
    }

    /// Vocodr's own copy first, then where Homebrew, Astral's installer and cargo put uv.
    public static func candidates(support: URL, home: URL) -> [URL] {
        [
            ownCopy(in: support), URL(filePath: "/opt/homebrew/bin/uv"), URL(filePath: "/usr/local/bin/uv"),
            home.appending(path: ".local/bin/uv"), home.appending(path: ".cargo/bin/uv"),
        ]
    }

    public static func find(
        support: URL = AppPaths.support, home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL? {
        candidates(support: support, home: home).first {
            FileManager.default.isExecutableFile(atPath: $0.path(percentEncoded: false))
        }
    }

    /// Fetches the archive, checks its sha256, unpacks it beside the download and moves uv into place
    /// last, so a failed or cut-short install never leaves a uv to find.
    public static func install(
        _ file: PinnedFile = archive, from url: URL = archiveURL, in support: URL = AppPaths.support,
        received: @Sendable (Int64) async -> Void
    ) async throws {
        let files = FileManager.default
        let work = support.appending(path: "uv-download", directoryHint: .isDirectory)
        let tarball = work.appending(path: file.path)
        try await ModelFetch.fetch(file, from: url, to: tarball, received: received)
        let unpacked = work.appending(path: "unpacked", directoryHint: .isDirectory)
        try? files.removeItem(at: unpacked)
        try files.createDirectory(at: unpacked, withIntermediateDirectories: true)
        let status = try await ChildProcess.run(
            URL(filePath: "/usr/bin/tar"),
            ["-xzf", tarball.path(percentEncoded: false), "-C", unpacked.path(percentEncoded: false)])
        let binary = unpacked.appending(path: "uv-aarch64-apple-darwin/uv")
        guard status == 0, files.isExecutableFile(atPath: binary.path(percentEncoded: false)) else {
            throw UVInstallError.unpack(status)
        }
        let destination = ownCopy(in: support)
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: destination)
        try files.moveItem(at: binary, to: destination)
        try? files.removeItem(at: work)
    }
}

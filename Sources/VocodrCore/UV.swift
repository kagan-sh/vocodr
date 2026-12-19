import Foundation

public enum UVInstallError: LocalizedError, Equatable {
    case unpack(Int32)
    case badBinary

    public var errorDescription: String? {
        switch self {
        case .unpack(let status): "The uv download did not unpack (tar exit \(status))."
        case .badBinary: "The unpacked uv did not match its checksum and was deleted."
        }
    }
}

/// uv installs the voice helper's Python env. Vocodr keeps its own from Astral's release, pinned like the models.
public enum UV {
    public static let version = "0.14.0"
    public static let archive = PinnedFile(
        path: "uv-aarch64-apple-darwin.tar.gz", size: 14_761_448,
        sha256: "9f29a3f22aff771cb5695eb5e3f77e359177e6d09ea0278b0aa3928ec6b63fb1")
    // a fixed https URL with a plain version: it always parses
    // swift-format-ignore: NeverForceUnwrap
    public static let archiveURL = URL(string: "https://github.com/astral-sh/uv/releases/download/\(version)/")!
        .appending(path: archive.path)

    public static let binary = PinnedFile(
        path: "uv", size: 28_655_088, sha256: "3442c0f9e86bdf9bbbe8f8d4cabf52162716644c322886ef75235bc216882f6a")

    public static func ownCopy(in support: URL) -> URL {
        support.appending(path: "uv/uv")
    }

    public static let systemCandidates = [URL(filePath: "/opt/homebrew/bin/uv"), URL(filePath: "/usr/local/bin/uv")]

    /// uv runs with Vocodr's grants, so one this user's apps could replace never counts: Vocodr's own
    /// copy only while it matches its pin, then a system uv only where `isOwnedByRoot`.
    public static func find(
        support: URL = AppPaths.support, binary: PinnedFile = binary, system: [URL] = systemCandidates
    ) -> URL? {
        let own = ownCopy(in: support)
        if FileHash.matches(own, binary) { return own }
        return system.map { $0.resolvingSymlinksInPath() }.first(where: isOwnedByRoot)
    }

    /// The file, after symlinks, and each folder above it: owned by root, writable by no one else.
    public static func isOwnedByRoot(_ url: URL) -> Bool {
        var path = url.resolvingSymlinksInPath().path(percentEncoded: false)
        guard FileManager.default.isExecutableFile(atPath: path) else { return false }
        while true {
            guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
                (attributes[.ownerAccountID] as? NSNumber)?.intValue == 0,
                let mode = (attributes[.posixPermissions] as? NSNumber)?.intValue, mode & 0o022 == 0
            else { return false }
            if path == "/" { return true }
            path = (path as NSString).deletingLastPathComponent
        }
    }

    /// Checks the archive, then the unpacked binary, and moves it into place last, read-only.
    public static func install(
        _ file: PinnedFile = archive, binary: PinnedFile = binary, from url: URL = archiveURL,
        in support: URL = AppPaths.support,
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
        let unpackedUV = unpacked.appending(path: "uv-aarch64-apple-darwin/uv")
        guard status == 0, files.isExecutableFile(atPath: unpackedUV.path(percentEncoded: false)) else {
            throw UVInstallError.unpack(status)
        }
        guard FileHash.matches(unpackedUV, binary) else {
            try? files.removeItem(at: work)
            throw UVInstallError.badBinary
        }
        let destination = ownCopy(in: support)
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? files.removeItem(at: destination)
        try files.moveItem(at: unpackedUV, to: destination)
        try files.setAttributes([.posixPermissions: 0o555], ofItemAtPath: destination.path(percentEncoded: false))
        try? files.removeItem(at: work)
    }
}

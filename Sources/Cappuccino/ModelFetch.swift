import CappuccinoCore
import Foundation

enum ModelFetchError: LocalizedError {
    case badHash(String)
    case http(Int, String)

    var errorDescription: String? {
        switch self {
        case .badHash(let path): "\(path) did not match its checksum and was deleted. Try again."
        case .http(let status, let path): "The download of \(path) failed (HTTP \(status))."
        }
    }
}

/// Downloads one pinned file in ranged pieces into `<file>.partial`, so a cancel, a quit or a lost
/// connection resumes where it stopped. The file takes its real name only after its sha256 matches.
enum ModelFetch {
    private static let piece: Int64 = 64 << 20

    static func fetch(
        _ file: PinnedFile, from url: URL, to destination: URL, received: @Sendable (Int64) async -> Void
    ) async throws {
        let files = FileManager.default
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let partial = destination.appendingPathExtension("partial")
        if !files.fileExists(atPath: partial.path(percentEncoded: false)) {
            files.createFile(atPath: partial.path(percentEncoded: false), contents: nil)
        }
        let handle = try FileHandle(forWritingTo: partial)
        defer { try? handle.close() }
        var offset = try handle.seekToEnd()
        if Int64(offset) > file.size {
            try handle.truncate(atOffset: 0)
            offset = 0
        }
        await received(Int64(offset))
        while Int64(offset) < file.size {
            try Task.checkCancellation()
            var request = URLRequest(url: url)
            let last = min(Int64(offset) + piece, file.size) - 1
            request.setValue("bytes=\(offset)-\(last)", forHTTPHeaderField: "Range")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            switch status {
            case 206: break
            case 200:
                try handle.truncate(atOffset: 0)
                offset = 0
            default: throw ModelFetchError.http(status, file.path)
            }
            try handle.write(contentsOf: data)
            offset += UInt64(data.count)
            await received(Int64(offset))
        }
        try handle.close()
        guard FileHash.matches(partial, file) else {
            try? files.removeItem(at: partial)
            throw ModelFetchError.badHash(file.path)
        }
        try? files.removeItem(at: destination)
        try files.moveItem(at: partial, to: destination)
    }
}

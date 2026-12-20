import CryptoKit
import Foundation

public enum FileHash {
    /// Reads the file in 4 MiB chunks, so a 2 GB model never sits in memory.
    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 4 << 20), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func matches(_ url: URL, _ file: PinnedFile) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey]), let size = values.fileSize,
            Int64(size) == file.size
        else { return false }
        return (try? sha256(of: url)) == file.sha256
    }
}

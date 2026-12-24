import Foundation

public enum AnnotationPhotos {
    public static let lifetime: TimeInterval = 24 * 60 * 60

    public static func prepare(_ folder: URL) throws {
        let manager = FileManager.default
        try manager.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder.path(percentEncoded: false))
    }

    public static func write(_ data: Data, to url: URL) throws {
        let path = url.path(percentEncoded: false)
        guard
            FileManager.default.createFile(
                atPath: path, contents: data, attributes: [.posixPermissions: 0o600])
        else { throw CocoaError(.fileWriteUnknown) }
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
    }

    public static func expired(in folder: URL, now: Date, keeping: Set<URL>) -> [URL] {
        let keep = Set(keeping.map { $0.standardizedFileURL.path(percentEncoded: false) })
        let keys: [URLResourceKey] = [.contentModificationDateKey, .isRegularFileKey]
        let files =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return files.filter { url in
            let path = url.standardizedFileURL.path(percentEncoded: false)
            guard !keep.contains(path),
                let values = try? url.resourceValues(forKeys: Set(keys)),
                values.isRegularFile == true,
                let modified = values.contentModificationDate
            else { return false }
            return now.timeIntervalSince(modified) > lifetime
        }
        .sorted { $0.path(percentEncoded: false) < $1.path(percentEncoded: false) }
    }

    @discardableResult
    public static func removeExpired(
        in folder: URL, now: Date = .now, keeping: Set<URL> = []
    ) -> [URL] {
        let stale = expired(in: folder, now: now, keeping: keeping)
        for url in stale { try? FileManager.default.removeItem(at: url) }
        return stale
    }
}

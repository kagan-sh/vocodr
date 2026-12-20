import Foundation

public enum HelperLog {
    public static let limit: UInt64 = 1 << 20
    public static let url = AppPaths.support.appending(path: "helper.log")

    public static var path: String {
        url.path(percentEncoded: false)
    }

    public static func open(at url: URL = HelperLog.url, maximumBytes: UInt64 = HelperLog.limit) -> FileHandle? {
        let path = url.path(percentEncoded: false)
        let files = FileManager.default
        if !files.fileExists(atPath: path) {
            files.createFile(atPath: path, contents: nil)
        }
        guard let handle = FileHandle(forWritingAtPath: path) else { return nil }
        let end = (try? handle.seekToEnd()) ?? 0
        if end > maximumBytes {
            try? handle.truncate(atOffset: 0)
            try? handle.seek(toOffset: 0)
        }
        return handle
    }
}

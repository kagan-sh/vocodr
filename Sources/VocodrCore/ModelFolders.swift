import Foundation

public struct ModelFolders: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public func folder(of id: String) -> URL {
        root.appending(path: id, directoryHint: .isDirectory)
    }

    public func url(of file: PinnedFile, from source: Source, in id: String) -> URL {
        folder(of: id).appending(path: source.localPath(of: file))
    }

    public func isComplete(_ entry: CatalogEntry) -> Bool {
        let files = FileManager.default
        return files.fileExists(atPath: folder(of: entry.id).path(percentEncoded: false))
            && entry.files.allSatisfy { source, file in
                files.fileExists(atPath: url(of: file, from: source, in: entry.id).path(percentEncoded: false))
            }
    }
}

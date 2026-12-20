/// What is on disk and what is downloading, by catalog id. Parts are tracked like any entry but
/// are never picked: they come with the first entry that needs them and go with the last.
public struct ModelShelf: Sendable {
    public enum State: Equatable, Sendable {
        case notDownloaded
        case downloading(Double)
        case downloaded
        case active
    }

    public enum Refusal: Error, Equatable, Sendable {
        case inUse
        case notDownloaded
    }

    public private(set) var installed: Set<String>
    private var progress: [String: Double] = [:]
    private var failures: [String: String] = [:]

    public init(installed: Set<String>) {
        self.installed = installed
    }

    /// An entry whose parts are missing counts as not downloaded: its download fetches the parts.
    public func state(of entry: CatalogEntry, active: Set<String>) -> State {
        if let fraction = progress[entry.id] { return .downloading(fraction) }
        guard isReady(entry) else { return .notDownloaded }
        return active.contains(entry.id) ? .active : .downloaded
    }

    public func failure(of id: String) -> String? {
        failures[id]
    }

    public var downloading: Set<String> {
        Set(progress.keys)
    }

    public func isReady(_ entry: CatalogEntry) -> Bool {
        installed.contains(entry.id) && entry.requires.allSatisfy(installed.contains)
    }

    /// Returns false when the entry is already ready or downloading.
    public mutating func begin(_ entry: CatalogEntry) -> Bool {
        guard !isReady(entry), progress[entry.id] == nil else { return false }
        failures[entry.id] = nil
        progress[entry.id] = 0
        return true
    }

    public mutating func advance(_ id: String, to fraction: Double) {
        guard progress[id] != nil else { return }
        progress[id] = min(max(fraction, 0), 1)
    }

    public mutating func installPart(_ id: String) {
        installed.insert(id)
    }

    public mutating func finish(_ id: String) {
        guard progress.removeValue(forKey: id) != nil else { return }
        installed.insert(id)
    }

    public mutating func cancel(_ id: String) {
        progress[id] = nil
    }

    public mutating func fail(_ id: String, _ message: String) {
        progress[id] = nil
        failures[id] = message
    }

    /// Removes the entry and every part no other downloaded entry needs; returns the ids to delete from disk.
    /// The active entries can't be deleted.
    public mutating func remove(_ id: String, active: Set<String>, catalog: Catalog) throws(Refusal) -> [String] {
        guard !active.contains(id) else { throw .inUse }
        guard installed.contains(id) else { throw .notDownloaded }
        let removed = removal(of: id, catalog: catalog)
        installed.subtract(removed)
        return removed
    }

    public func removal(of id: String, catalog: Catalog) -> [String] {
        let others = installed.subtracting([id])
        let stillNeeded = Set(others.compactMap(catalog.entry).flatMap(\.requires))
        let orphans = (catalog.entry(id)?.requires ?? []).filter { others.contains($0) && !stillNeeded.contains($0) }
        return [id] + orphans
    }

    public func downloadSize(of entry: CatalogEntry, catalog: Catalog) -> Int64 {
        catalog.closure(of: entry).filter { !installed.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    public func sizeOnDisk(of entry: CatalogEntry, catalog: Catalog) -> Int64 {
        let weights = catalog.weights(of: entry)
        return entry.size + (weights == entry ? 0 : weights.size)
    }

    public func freedSize(byDeleting entry: CatalogEntry, catalog: Catalog) -> Int64 {
        removal(of: entry.id, catalog: catalog).compactMap(catalog.entry).reduce(0) { $0 + $1.size }
    }

    public func spaceUsed(catalog: Catalog) -> Int64 {
        installed.compactMap(catalog.entry).reduce(0) { $0 + $1.size }
    }
}

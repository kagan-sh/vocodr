import FluidAudio
import Foundation
import OSLog
import Observation
import VocodrCore

/// The models on disk: downloads them one at a time in the background (they outlive the Settings
/// window), deletes them, and tells the app when what is installed changes.
@MainActor
@Observable
final class ModelLibrary {
    let catalog: Catalog
    private(set) var shelf = ModelShelf(installed: [])
    /// Downloads whose time left is known; the voice helper install has none.
    private(set) var timeLeft: [String: Duration] = [:]

    @ObservationIgnored var onChange: @MainActor () -> Void = {}
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private var queue: [String] = []
    @ObservationIgnored private var running: (id: String, task: Task<Void, Never>)?
    @ObservationIgnored private var speed: [String: (start: ContinuousClock.Instant, bytes: Int64)] = [:]
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "models")

    init(catalog: Catalog, preferences: Preferences) {
        self.catalog = catalog
        self.preferences = preferences
    }

    static func bundledCatalog() throws -> Catalog {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json") else {
            throw CatalogError.unreadable("catalog.json is not in the app")
        }
        return try Catalog.decode(try Data(contentsOf: url))
    }

    /// FluidAudio fetches missing files from Hugging Face's moving `main` branch. Every file it needs is
    /// already in place from the pinned catalog, so any fetch it tries is a bug: point it nowhere.
    nonisolated static func forbidUnpinnedDownloads() {
        ModelRegistry.baseURL = "https://pinned-downloads-only.invalid"
    }

    nonisolated static let folders = ModelFolders(root: AppPaths.models)

    /// `inUse` holds the models loaded now: the picks, or the fallbacks that stand in for them.
    func state(of entry: CatalogEntry, inUse: Set<String>) -> ModelShelf.State {
        shelf.state(of: entry, active: inUse)
    }

    /// What a download of this entry fetches: the entry and the parts not yet on disk.
    func downloadSize(of entry: CatalogEntry) -> Int64 {
        catalog.closure(of: entry).filter { !shelf.installed.contains($0.id) }.reduce(0) { $0 + $1.size }
    }

    func needsHelper(_ entry: CatalogEntry) -> CatalogEntry? {
        catalog.environment(of: entry).flatMap { shelf.installed.contains($0.id) ? nil : $0 }
    }

    func sizeOnDisk(of entry: CatalogEntry) -> Int64 {
        let weights = catalog.weights(of: entry)
        return entry.size + (weights == entry ? 0 : weights.size)
    }

    func freedSize(byDeleting entry: CatalogEntry) -> Int64 {
        shelf.removal(of: entry.id, catalog: catalog).compactMap(catalog.entry).reduce(0) { $0 + $1.size }
    }

    var spaceUsed: Int64 {
        shelf.installed.compactMap(catalog.entry).reduce(0) { $0 + $1.size }
    }

    func isReady(_ entry: CatalogEntry) -> Bool {
        shelf.isReady(entry)
    }

    /// Moves files from where earlier versions kept them, then reads what is on disk.
    func prepare() async {
        await Self.adoptEarlierFiles(catalog)
        let installed = await Self.scan(catalog)
        shelf = ModelShelf(installed: installed)
        logger.info("installed: \(installed.sorted().joined(separator: ", "), privacy: .public)")
        if !catalog.entries(of: .hearing).contains(where: isReady) {
            download(preferences.hearingModel)
        }
        onChange()
    }

    func download(_ id: String) {
        guard let entry = catalog.entry(id), shelf.begin(entry) else { return }
        queue.append(id)
        startNext()
    }

    func cancel(_ id: String) {
        queue.removeAll { $0 == id }
        if running?.id == id { running?.task.cancel() }
        shelf.cancel(id)
        timeLeft[id] = nil
    }

    /// Refuses the picks and `inUse`, the models loaded now (a fallback included). The folders are
    /// moved aside at once and removed off the main thread: a voice helper is thousands of files.
    func delete(_ id: String, inUse: Set<String>) throws(ModelShelf.Refusal) {
        let keep = inUse.union([preferences.hearingModel, preferences.voiceModel])
        let removed = try shelf.remove(id, active: keep, catalog: catalog)
        let trash = AppPaths.support.appending(path: "deleting-\(UUID().uuidString)", directoryHint: .isDirectory)
        let files = FileManager.default
        try? files.createDirectory(at: trash, withIntermediateDirectories: true)
        for id in removed {
            try? files.moveItem(at: Self.folders.folder(of: id), to: trash.appending(path: id))
            logger.info("deleted \(id, privacy: .public)")
        }
        Task.detached(priority: .utility) { try? FileManager.default.removeItem(at: trash) }
        onChange()
    }

    private func startNext() {
        guard running == nil, let id = queue.first, let entry = catalog.entry(id) else { return }
        queue.removeFirst()
        running = (id, Task { await run(entry) })
    }

    private func run(_ entry: CatalogEntry) async {
        let needed = catalog.closure(of: entry).filter { !shelf.installed.contains($0.id) }
        let total = needed.reduce(0) { $0 + $1.size }
        var done: Int64 = 0
        speed[entry.id] = nil
        do {
            for part in needed {
                let before = done
                try await fetch(part) { [weak self] bytes in
                    await self?.report(entry.id, bytes: before + bytes, of: total)
                }
                done += part.size
                if part.id != entry.id { shelf.installPart(part.id) }
            }
            shelf.finish(entry.id)
            logger.info("downloaded \(entry.id, privacy: .public)")
            onChange()
        } catch {
            if Task.isCancelled {
                logger.info("cancelled \(entry.id, privacy: .public)")
            } else {
                logger.error("\(entry.id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
                shelf.fail(entry.id, error.localizedDescription)
            }
        }
        timeLeft[entry.id] = nil
        running = nil
        startNext()
    }

    private func fetch(_ entry: CatalogEntry, received: @escaping @Sendable (Int64) async -> Void) async throws {
        let folder = Self.folders.folder(of: entry.id)
        if entry.engine == .uv {
            try await HelperEnvironment.install(in: folder)
            return
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var done: Int64 = 0
        for (source, file) in entry.files {
            let destination = Self.folders.url(of: file, from: source, in: entry.id)
            if !FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
                let before = done
                try await ModelFetch.fetch(file, from: source.url(of: file), to: destination) {
                    await received(before + $0)
                }
            }
            done += file.size
            await received(done)
        }
    }

    // Time left comes from the speed since the first report, so resumed bytes do not count as fast.
    private func report(_ id: String, bytes: Int64, of total: Int64) {
        guard total > 0 else { return }
        shelf.advance(id, to: Double(bytes) / Double(total))
        let now = ContinuousClock.now
        guard let (start, startBytes) = speed[id] else {
            speed[id] = (now, bytes)
            return
        }
        let seconds = (now - start) / .seconds(1)
        let rate = Double(bytes - startBytes) / seconds
        timeLeft[id] = seconds > 2 && rate > 0 ? .seconds(Double(total - bytes) / rate) : nil
    }

    private nonisolated static func scan(_ catalog: Catalog) async -> Set<String> {
        Set(
            catalog.models.filter { entry in
                entry.engine == .uv
                    ? HelperEnvironment.isInstalled(in: folders.folder(of: entry.id)) : folders.isComplete(entry)
            }.map(\.id))
    }

    // Slices 1 and 2 kept Parakeet and Silero in FluidAudio's folder, Caramel-2 in `caramel-2`, and an
    // env without Qwen3-TTS in `helper`. Files that match the catalog move in; the rest is deleted, and
    // so are deletes that a quit cut short. Then weights kept in a voice's folder move to their part.
    private nonisolated static func adoptEarlierFiles(_ catalog: Catalog) async {
        let fluidAudio = URL.applicationSupportDirectory.appending(path: "FluidAudio/Models")
        let earlier = [
            ("caramel-2-male", AppPaths.support.appending(path: "caramel-2")),
            ("parakeet-tdt-v3", fluidAudio.appending(path: "parakeet-tdt-0.6b-v3")),
            ("silero-vad", fluidAudio.appending(path: "silero-vad")),
        ]
        let files = FileManager.default
        for (id, old) in earlier where files.fileExists(atPath: old.path(percentEncoded: false)) {
            guard let entry = catalog.entry(id) else { continue }
            let weights = catalog.weights(of: entry)
            try? files.createDirectory(at: folders.folder(of: id), withIntermediateDirectories: true)
            for (source, file) in weights.files {
                let from = old.appending(path: file.path)
                let to = folders.url(of: file, from: source, in: weights.id)
                guard !files.fileExists(atPath: to.path(percentEncoded: false)), FileHash.matches(from, file) else {
                    continue
                }
                try? files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? files.moveItem(at: from, to: to)
            }
            try? files.removeItem(at: old)
        }
        try? files.removeItem(at: AppPaths.support.appending(path: "helper"))
        let support = (try? files.contentsOfDirectory(at: AppPaths.support, includingPropertiesForKeys: nil)) ?? []
        for unfinished in support where unfinished.lastPathComponent.hasPrefix("deleting-") {
            try? files.removeItem(at: unfinished)
        }
        folders.adoptSharedWeights(catalog)
    }
}

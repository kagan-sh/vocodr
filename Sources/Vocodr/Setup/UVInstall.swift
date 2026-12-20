import Observation
import VocodrCore

/// Whether this Mac has uv for the voice helper, and Vocodr's own install of it.
@MainActor
@Observable
final class UVInstall {
    enum State: Equatable {
        case missing
        case installing(Double)
        case failed(String)
        case found
    }

    private(set) var state = State.missing
    @ObservationIgnored private var installTask: Task<Void, Never>?

    init() {
        refresh()
    }

    /// Picks up a uv installed meanwhile, say with Homebrew, or notices that Vocodr's own copy changed.
    func refresh() {
        if case .installing = state { return }
        if UV.find() != nil {
            state = .found
        } else if state == .found {
            state = .missing
        }
    }

    func install() {
        if case .installing = state { return }
        state = .installing(0)
        installTask = Task {
            defer { installTask = nil }
            do {
                try await UV.install { [weak self] bytes in await self?.advance(to: bytes) }
                guard !Task.isCancelled else { return }
                state = .found
            } catch {
                guard !Task.isCancelled else { return }
                state = .failed(error.localizedDescription)
            }
        }
    }

    func cancel() {
        installTask?.cancel()
        installTask = nil
        if case .installing = state { state = .missing }
    }

    private func advance(to bytes: Int64) {
        guard case .installing = state else { return }
        state = .installing(Double(bytes) / Double(UV.archive.size))
    }
}

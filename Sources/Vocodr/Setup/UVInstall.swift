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
        Task {
            do {
                try await UV.install { [weak self] bytes in await self?.advance(to: bytes) }
                state = .found
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func advance(to bytes: Int64) {
        guard case .installing = state else { return }
        state = .installing(Double(bytes) / Double(UV.archive.size))
    }
}

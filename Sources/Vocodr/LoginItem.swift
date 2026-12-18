import Observation
import ServiceManagement

/// Open at login through `SMAppService.mainApp`. Off until the person turns it on.
@MainActor
@Observable
final class LoginItem {
    enum State: Equatable {
        case on
        case off
        case needsApproval
    }

    private(set) var state = State.off
    private(set) var problem: String?

    func refresh() {
        // Before the first register, macOS reports the main app as not found.
        state =
            switch SMAppService.mainApp.status {
            case .enabled: .on
            case .requiresApproval: .needsApproval
            case .notRegistered, .notFound: .off
            @unknown default: .off
            }
    }

    func set(_ on: Bool) {
        do {
            if on {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            problem = nil
        } catch {
            problem = error.localizedDescription
        }
        refresh()
    }

    func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

import AppKit
import Observation
import Sparkle

@MainActor
@Observable
final class Updater: NSObject, SPUStandardUserDriverDelegate {
    private(set) var isAvailable = false
    private(set) var canCheckForUpdates = false
    private(set) var availableUpdateVersion: String?
    var automaticallyChecksForUpdates = false {
        didSet {
            if let updater = controller?.updater,
                updater.automaticallyChecksForUpdates != automaticallyChecksForUpdates
            {
                updater.automaticallyChecksForUpdates = automaticallyChecksForUpdates
            }
        }
    }
    var automaticallyDownloadsUpdates = false {
        didSet {
            if let updater = controller?.updater,
                updater.automaticallyDownloadsUpdates != automaticallyDownloadsUpdates
            {
                updater.automaticallyDownloadsUpdates = automaticallyDownloadsUpdates
            }
        }
    }

    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []

    override init() {
        super.init()
        guard Self.shouldStart else { return }
        let controller = SPUStandardUpdaterController(
            startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
        self.controller = controller
        let updater = controller.updater
        isAvailable = true
        canCheckForUpdates = updater.canCheckForUpdates
        automaticallyChecksForUpdates = updater.automaticallyChecksForUpdates
        automaticallyDownloadsUpdates = updater.automaticallyDownloadsUpdates
        observations = [
            updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] _, change in
                guard let value = change.newValue else { return }
                MainActor.assumeIsolated { self?.canCheckForUpdates = value }
            },
            updater.observe(\.automaticallyChecksForUpdates, options: [.new]) { [weak self] _, change in
                guard let value = change.newValue else { return }
                MainActor.assumeIsolated {
                    if self?.automaticallyChecksForUpdates != value { self?.automaticallyChecksForUpdates = value }
                }
            },
            updater.observe(\.automaticallyDownloadsUpdates, options: [.new]) { [weak self] _, change in
                guard let value = change.newValue else { return }
                MainActor.assumeIsolated {
                    if self?.automaticallyDownloadsUpdates != value { self?.automaticallyDownloadsUpdates = value }
                }
            },
        ]
    }

    func start() {
        controller?.startUpdater()
    }

    func checkForUpdates() {
        guard let controller else { return }
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    nonisolated func standardUserDriverWillShowModalAlert() {
        MainActor.assumeIsolated {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate()
        }
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        let version = update.displayVersionString
        let userInitiated = state.userInitiated
        MainActor.assumeIsolated {
            if !userInitiated { availableUpdateVersion = version }
            if handleShowingUpdate {
                NSApp.setActivationPolicy(.regular)
                NSApp.activate()
            }
        }
    }

    nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        MainActor.assumeIsolated { availableUpdateVersion = nil }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated {
            availableUpdateVersion = nil
            Task { @MainActor in NSApp.demoteIfNoWindows() }
        }
    }

    private static var shouldStart: Bool {
        guard Rehearsal.takes == nil,
            Bundle.main.bundleIdentifier == "sh.kagan.vocodr",
            let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
            !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return false }
        return true
    }
}

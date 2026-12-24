import AppKit
import Observation
import SwiftUI
import VocodrCore

/// The setup window and helper panel beside System Settings. Opens at launch only while an
/// essential is missing, and from the menu bar at any time.
@MainActor
@Observable
final class SetupPresenter: NSObject, NSWindowDelegate {
    static let windowID = NSUserInterfaceItemIdentifier("setup")

    @ObservationIgnored let dictation: Dictation
    @ObservationIgnored let voice: Voice
    @ObservationIgnored let preferences: Preferences
    @ObservationIgnored let library: ModelLibrary
    @ObservationIgnored let devices: AudioDevices
    @ObservationIgnored let permissions: Permissions
    @ObservationIgnored let uv = UVInstall()
    @ObservationIgnored let micLevel: MicLevel
    @ObservationIgnored var onOpenSettings: (@MainActor () -> Void)?

    private(set) var cliCommand = "vocodr"
    private(set) var cliInstalledOnPath = false
    private(set) var cliMessage: String?
    private(set) var pendingVoiceDownload = false

    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private let annotation: AnnotationSession
    @ObservationIgnored private var window: NSWindow?
    @ObservationIgnored private var sidecar: PermissionSidecar?
    @ObservationIgnored private var permissionPoll: Task<Void, Never>?
    @ObservationIgnored private var cliRefreshTask: Task<Void, Never>?

    init(
        dictation: Dictation, voice: Voice, preferences: Preferences, library: ModelLibrary, devices: AudioDevices,
        microphone: Microphone, annotation: AnnotationSession
    ) {
        self.dictation = dictation
        self.voice = voice
        self.preferences = preferences
        self.library = library
        self.devices = devices
        self.microphone = microphone
        self.annotation = annotation
        self.permissions = Permissions(annotation: annotation)
        self.micLevel = MicLevel(microphone: microphone)
    }

    var currentMicrophoneName: String? { devices.microphones.current?.name }

    var state: SetupState {
        let talkAndDraw: TalkAndDrawSetup =
            !preferences.talkAndDraw ? .off : (permissions.screenRecording ? .ready : .needsScreenRecording)
        return SetupState(
            microphone: permissions.microphone,
            canPaste: permissions.canPaste,
            hasHearing: library.catalog.entries(of: .hearing).contains(where: library.isReady),
            hasVoice: library.catalog.entries(of: .voice).contains(where: library.isReady),
            hasCLI: cliInstalledOnPath,
            talkAndDraw: talkAndDraw)
    }

    var activeModelsProgress: SetupModelsProgress? {
        let inUse = library.inUse(dictation: dictation, voice: voice)
        if let hearing = library.catalog.entry(preferences.hearingModel),
            case .downloading(let fraction) = library.state(of: hearing, inUse: inUse)
        {
            return SetupModelsProgress(label: hearing.name, fraction: fraction, timeLeft: library.timeLeft[hearing.id])
        }
        if case .installing(let fraction) = uv.state {
            return SetupModelsProgress(label: "Installing uv", fraction: fraction)
        }
        if let voiceEntry = library.catalog.entry(preferences.voiceModel),
            case .downloading(let fraction) = library.state(of: voiceEntry, inUse: inUse)
        {
            return SetupModelsProgress(
                label: voiceEntry.name, fraction: fraction, timeLeft: library.timeLeft[voiceEntry.id])
        }
        return nil
    }

    var modelsFailure: String? {
        if let hearing = library.catalog.entry(preferences.hearingModel),
            let error = library.shelf.failure(of: hearing.id)
        {
            return error
        }
        if case .failed(let reason) = uv.state {
            return "\(reason) Or install it in Terminal: brew install uv"
        }
        if let voiceEntry = library.catalog.entry(preferences.voiceModel),
            let error = library.shelf.failure(of: voiceEntry.id)
        {
            return error
        }
        return nil
    }

    /// After the models on disk are known.
    func openIfNeeded() {
        permissions.refresh()
        if state.opensAtLaunch(dismissed: preferences.dismissedSetup) { show() }
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        // A menu bar app may not take focus from the front app; a regular app may.
        NSApp.setActivationPolicy(.regular)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        permissions.refresh()
        uv.refresh()
        startLiveMeter()
        startPermissionPolling()
        startCLIRefresh()
    }

    func close(dismissing: Bool = false) {
        if dismissing { preferences.dismissedSetup = true }
        window?.close()
    }

    func finish() { close(dismissing: true) }
    func stopLiveMeter() { micLevel.stop() }

    func openSettings() {
        NSApp.setActivationPolicy(.regular)
        onOpenSettings?()
        Task { NSApp.activate() }
    }

    func windowWillClose(_ notification: Notification) {
        permissionPoll?.cancel()
        permissionPoll = nil
        cliRefreshTask?.cancel()
        cliRefreshTask = nil
        stopLiveMeter()
        closeSidecar()
        NSApp.demoteIfNoWindows(excluding: window)
    }

    func startLiveMeter() {
        guard permissions.microphone == .allowed else { return }
        micLevel.start()
    }

    func allowMicrophone() async {
        _ = await microphone.requestAccess(device: devices.microphones.current?.id)
        permissions.refresh()
        startLiveMeter()
    }

    func openMicrophoneSettings() {
        open(pane: "Privacy_Microphone")
        showSidecar(kind: .microphone)
    }

    /// Prompts macOS to add Vocodr to the list so the sidecar can guide turning it on.
    func openPasteSettings() {
        Paster.askForAccessibility()
        open(pane: "Privacy_Accessibility")
        showSidecar(kind: .paste)
    }

    func turnOnTalkAndDraw() {
        preferences.talkAndDraw = true
        annotation.requestScreenRecordingPermission()
        permissions.refresh()
    }

    func openScreenRecordingSettings() {
        open(pane: "Privacy_ScreenCapture")
        showSidecar(kind: .screen)
    }

    func downloadModels() {
        if let hearing = library.catalog.entry(preferences.hearingModel), !library.isReady(hearing) {
            library.download(hearing.id)
        }
        if let voiceEntry = library.catalog.entry(preferences.voiceModel), !library.isReady(voiceEntry) {
            if library.needsHelper(voiceEntry) != nil && uv.state != .found {
                pendingVoiceDownload = true
                uv.install()
            } else {
                library.download(voiceEntry.id)
            }
        }
    }

    func completePendingVoiceDownloadIfNeeded() {
        guard pendingVoiceDownload, uv.state == .found else { return }
        pendingVoiceDownload = false
        if let voiceEntry = library.catalog.entry(preferences.voiceModel), !library.isReady(voiceEntry) {
            library.download(voiceEntry.id)
        }
    }

    func cancelModelsDownload() {
        pendingVoiceDownload = false
        uv.cancel()
        library.cancel(preferences.hearingModel)
        library.cancel(preferences.voiceModel)
    }

    func installCLI() {
        switch SetupCLI.install() {
        case .linked(let path):
            cliMessage = nil
            startCLIRefresh(linkedAt: path)
        case .failed(let message):
            cliMessage = message
        }
    }

    // Grants change in System Settings without notifying the app, so poll while setup is open.
    private func startPermissionPolling() {
        permissionPoll?.cancel()
        permissionPoll = Task { [weak self] in
            while !Task.isCancelled, let self {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { break }
                permissions.refresh()
            }
        }
    }

    private func startCLIRefresh(linkedAt: String? = nil) {
        cliRefreshTask?.cancel()
        cliRefreshTask = Task { [weak self] in
            let found = await SetupCLI.findOnPath()
            guard !Task.isCancelled, let self else { return }
            if found == "vocodr" {
                cliCommand = "vocodr"
                cliInstalledOnPath = true
                cliMessage = nil
            } else {
                cliCommand = linkedAt ?? found
                cliInstalledOnPath = false
                if let linkedAt {
                    let folder = URL(filePath: linkedAt).deletingLastPathComponent().path(percentEncoded: false)
                    cliMessage = "Linked at \(linkedAt). Add \(folder) to your PATH."
                }
            }
        }
    }

    private func showSidecar(kind: PermissionSidecar.Kind) {
        if sidecar?.kind != kind {
            closeSidecar()
            sidecar = PermissionSidecar(kind: kind, permissions: permissions) { [weak self] in
                self?.backToSetup()
            }
        }
        sidecar?.show()
    }

    private func backToSetup() {
        closeSidecar()
        guard let window, window.isVisible else { return }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
    }

    private func closeSidecar() {
        sidecar?.close()
        sidecar = nil
    }

    private func open(pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }

    private func makeWindow() -> NSWindow {
        let controller = NSHostingController(rootView: SetupView(setup: self))
        controller.sizingOptions = [.preferredContentSize]
        let window = NSWindow(contentViewController: controller)
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.title = "Vocodr Setup"
        window.identifier = Self.windowID
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.delegate = self
        window.center()
        return window
    }
}

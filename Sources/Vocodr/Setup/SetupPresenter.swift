import AVFoundation
import AppKit
import SwiftUI
import VocodrCore

/// The first-run setup window and the helper panel beside System Settings. It opens by itself at
/// launch while the talk key lacks something it needs, and from the menu at any time.
@MainActor
final class SetupPresenter: NSObject, NSWindowDelegate {
    static let windowID = NSUserInterfaceItemIdentifier("setup")

    let dictation: Dictation
    let voice: Voice
    let preferences: Preferences
    let library: ModelLibrary
    let loginItem: LoginItem
    let permissions = Permissions()
    let uv = UVInstall()
    private let devices: AudioDevices
    private let microphone: Microphone
    private var window: NSWindow?
    private var sidecar: PermissionSidecar?

    init(
        dictation: Dictation, voice: Voice, preferences: Preferences, library: ModelLibrary, devices: AudioDevices,
        microphone: Microphone, loginItem: LoginItem
    ) {
        self.dictation = dictation
        self.voice = voice
        self.preferences = preferences
        self.library = library
        self.devices = devices
        self.microphone = microphone
        self.loginItem = loginItem
    }

    var state: SetupState {
        SetupState(
            microphone: permissions.microphone, canPaste: permissions.canPaste,
            hasHearing: library.catalog.entries(of: .hearing).contains(where: library.isReady),
            hasVoice: library.catalog.entries(of: .voice).contains(where: library.isReady))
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
    }

    /// Esc and the close button keep the step for next time; "Not now" and Done also stop it opening by itself.
    func close(dismissing: Bool = false) {
        if dismissing { preferences.dismissedSetup = true }
        window?.close()
    }

    func finish() {
        preferences.setupStep = .welcome
        close(dismissing: true)
    }

    func windowWillClose(_ notification: Notification) {
        closeSidecar()
        let others = NSApp.windows.contains {
            $0 !== window && $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel)
        }
        if !others { NSApp.setActivationPolicy(.accessory) }
    }

    func allowMicrophone() async {
        if await AVCaptureDevice.requestAccess(for: .audio) { microphone.use(devices.microphones.current?.id) }
        permissions.refresh()
    }

    func openMicrophoneSettings() {
        open(pane: "Privacy_Microphone")
    }

    /// The first ask puts Vocodr in the Accessibility list, switched off, so the sidecar can say
    /// "turn it on"; the system's own alert opens the same pane.
    func openPasteSettings() {
        Paster.askForAccessibility()
        open(pane: "Privacy_Accessibility")
        let sidecar = sidecar ?? PermissionSidecar(permissions: permissions) { [weak self] in self?.backToSetup() }
        self.sidecar = sidecar
        sidecar.show()
    }

    /// The person turned Vocodr on: the sidecar says so for a moment, then setup comes back.
    func pasteAllowed() {
        guard sidecar != nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            backToSetup()
        }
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
        let window = NSWindow(contentViewController: NSHostingController(rootView: SetupView(setup: self)))
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.title = "Vocodr Setup"
        window.identifier = Self.windowID
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        window.delegate = self
        window.center()
        return window
    }
}

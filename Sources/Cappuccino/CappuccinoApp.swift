import AppKit
import CappuccinoCore
import FluidAudio
import OSLog
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let preferences = Preferences()
    lazy var library = ModelLibrary(catalog: Self.catalog, preferences: preferences)
    lazy var voice = Voice(preferences: preferences, library: library)
    lazy var devices = AudioDevices { [weak self] in self?.voice.useSpeaker($0) }
    lazy var dictation = Dictation(voice: voice, preferences: preferences, devices: devices, library: library)
    lazy var commands = AgentCommands(voice: voice, dictation: dictation)
    let loginItem = LoginItem()
    lazy var pill = PillPresenter(dictation: dictation, voice: voice)
    lazy var pulse = MenuBarPulse { [unowned self] in
        dictation.status == .recording || voice.isSpeaking
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)
        NSApp.servicesProvider = ReadAloudService(commands: commands)
        listenForAgents()
        devices.start()
        dictation.start()
        _ = pill
        library.onChange = { [unowned self] in
            dictation.refresh()
            voice.refresh()
        }
        Task { await library.prepare() }
    }

    /// The catalog ships inside the app; without it the app can't know any model, so it stops.
    private static let catalog: Catalog = {
        do {
            return try ModelLibrary.bundledCatalog()
        } catch {
            fatalError("The model catalog is broken: \(error)")
        }
    }()

    private func listenForAgents() {
        let commands = commands
        do {
            try FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
            try SocketServer.listen(at: AppPaths.socket) { await commands.respond(to: $0) }
        } catch {
            Logger(subsystem: "sh.kagan.cappuccino", category: "socket").error("not listening: \(error)")
        }
    }
}

struct CappuccinoApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(
                dictation: delegate.dictation, voice: delegate.voice,
                preferences: delegate.preferences, library: delegate.library, devices: delegate.devices
            )
        } label: {
            MenuBarLabel(pulse: delegate.pulse, isListening: delegate.dictation.status == .recording)
        }
        Window("Cappuccino Settings", id: SettingsView.windowID) {
            SettingsView(
                dictation: delegate.dictation, voice: delegate.voice, preferences: delegate.preferences,
                devices: delegate.devices, loginItem: delegate.loginItem, library: delegate.library
            )
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

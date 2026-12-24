import AppKit
import FluidAudio
import OSLog
import SwiftUI
import VocodrCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let preferences: Preferences
    let headless: Bool
    lazy var library = ModelLibrary(
        catalog: Self.catalog, preferences: preferences, downloadsEnabled: !headless)
    lazy var voice: Voice = {
        #if DEBUG
            if headless {
                let headless = Headless.shared
                return Voice(
                    preferences: preferences, library: library, speech: headless.speech,
                    engine: { _, _ in headless.makeEngine() }, ready: { $0.kind == .voice })
            }
        #endif
        return Voice(preferences: preferences, library: library)
    }()
    let microphone: Microphone
    let paster: Paster
    lazy var annotation: AnnotationSession = {
        #if DEBUG
            if headless {
                return AnnotationSession(
                    preferences: preferences, microphone: microphone, surface: Headless.shared.annotationSurface)
            }
        #endif
        return AnnotationSession(preferences: preferences, microphone: microphone)
    }()
    lazy var devices = AudioDevices(
        onSpeakerChange: { [weak self] in self?.voice.useSpeaker($0) },
        onMicrophoneChange: { [weak self] in self?.microphone.use($0?.id) }
    )
    lazy var dictation: Dictation = {
        var ready: ((CatalogEntry) -> Bool)?
        var load: ((CatalogEntry, CatalogEntry) async throws -> any Transcribing)?
        #if DEBUG
            if headless {
                let headless = Headless.shared
                ready = { $0.kind == .hearing }
                load = { pick, vad in try await headless.makeTranscriber(pick, vad) }
            }
        #endif
        return Dictation(
            voice: voice, preferences: preferences, devices: devices, library: library, microphone: microphone,
            paster: paster, annotation: annotation, delivery: Rehearsal.takes == nil ? .paste : .log,
            hearingReady: ready, loadHearing: load)
    }()
    lazy var callMode = CallModeController(
        dictation: dictation, voice: voice, preferences: preferences, devices: devices, microphone: microphone,
        paster: paster, annotation: annotation
    )
    lazy var commands = AgentCommands(voice: voice, dictation: dictation, callMode: callMode, preferences: preferences)
    let loginItem = LoginItem()
    let updater = Updater()
    private var powerObservers: [any NSObjectProtocol] = []
    lazy var pill = PillPresenter(
        dictation: dictation, voice: voice, callMode: callMode, preferences: preferences, annotation: annotation)
    lazy var knob = MenuBarKnob(dictation: dictation, voice: voice, callMode: callMode)
    lazy var setup = SetupPresenter(
        dictation: dictation, voice: voice, preferences: preferences, library: library, devices: devices,
        microphone: microphone, annotation: annotation
    )

    override init() {
        #if DEBUG
            headless = Headless.isActive
            preferences = headless ? Preferences(store: Headless.shared.defaults) : Preferences()
            paster = headless ? Paster(pasteboard: Headless.shared.pasteboard) : Paster()
        #else
            headless = false
            preferences = Preferences()
            paster = Paster()
        #endif
        microphone = Microphone()
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)
        if !headless { NSApp.servicesProvider = ReadAloudService(commands: commands) }
        listenForAgents()
        if !headless {
            devices.start()
            watchPower()
            updater.start()
        }
        dictation.onWillBeginTake = { [weak self] in self?.callMode.stop() }
        annotation.onAnnounce = { message in
            Announcement.post(message)
        }
        annotation.onNotice = { [weak self] in self?.dictation.showNotice($0) }
        annotation.onStartTake = { [weak self] in self?.dictation.startTakeWithDrawing() }
        annotation.onDrawingBegan = { [weak self] in self?.callMode.drawingTurnedOn() }
        annotation.onDrawingEnded = { [weak self] in self?.callMode.drawingTurnedOff() }
        annotation.keptPhotos = { [weak self] in self?.dictation.kept.photos ?? [] }
        annotation.start()
        dictation.start()
        callMode.startHotkey()
        _ = pill
        library.onChange = { [unowned self] in
            dictation.refresh()
            voice.refresh()
        }
        Task {
            await library.prepare()
            if !headless, Rehearsal.takes == nil { setup.openIfNeeded() }
        }
        if let takes = Rehearsal.takes { Task { await Rehearsal.run(takes, with: dictation) } }
    }

    // The catalog ships inside the app; without it the app can't know any model, so it stops.
    private static let catalog: Catalog = {
        do {
            #if DEBUG
                if let path = ProcessInfo.processInfo.environment["VOCODR_CATALOG"] {
                    return try Catalog.decode(try Data(contentsOf: URL(filePath: path)))
                }
            #endif
            return try ModelLibrary.bundledCatalog()
        } catch {
            fatalError("The model catalog is broken: \(error)")
        }
    }()

    private func watchPower() {
        let center = NSWorkspace.shared.notificationCenter
        powerObservers = [
            center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.callMode.stop()
                    _ = self?.dictation.cancelTake()
                    self?.microphone.sleep()
                }
            },
            center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.devices.refresh(after: .milliseconds(350)) { [weak self] in
                        self?.microphone.wake()
                    }
                }
            },
        ]
    }

    private func listenForAgents() {
        let commands = commands
        do {
            try FileManager.default.createDirectory(at: AppPaths.support, withIntermediateDirectories: true)
            try SocketServer.listen(at: AppPaths.socket) { await commands.respond(to: $0) }
        } catch {
            Logger(subsystem: "sh.kagan.vocodr", category: "socket").error("not listening: \(error)")
        }
    }
}

struct VocodrApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuContent(
                dictation: delegate.dictation, voice: delegate.voice, callMode: delegate.callMode,
                preferences: delegate.preferences, library: delegate.library, devices: delegate.devices,
                setup: delegate.setup, updater: delegate.updater
            )
        } label: {
            MenuBarLabel(
                knob: delegate.knob,
                isListening: delegate.dictation.status.isListening || delegate.callMode.isListening,
                isSpeaking: delegate.voice.isSpeaking, setup: delegate.setup)
        }
        Window("Vocodr Settings", id: SettingsView.windowID) {
            SettingsView(
                dictation: delegate.dictation, voice: delegate.voice, callMode: delegate.callMode,
                preferences: delegate.preferences, devices: delegate.devices, microphone: delegate.microphone,
                loginItem: delegate.loginItem, library: delegate.library, updater: delegate.updater
            )
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
        Window("Vocodr Quick Guide", id: QuickGuideView.windowID) {
            QuickGuideView(preferences: delegate.preferences)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(.suppressed)
        .restorationBehavior(.disabled)
    }
}

extension OpenWindowAction {
    @MainActor
    func openAndActivate(id: String) {
        NSApp.setActivationPolicy(.regular)
        callAsFunction(id: id)
        Task { NSApp.activate() }
    }
}

extension NSApplication {
    func demoteIfNoWindows(excluding closing: NSWindow? = nil) {
        let hasWindow = windows.contains {
            $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel)
        }
        if !hasWindow { setActivationPolicy(.accessory) }
    }
}

struct JoinsActiveSpace: NSViewRepresentable {
    var movableByBackground = false

    func makeNSView(context: Context) -> NSView {
        SpaceJoiningView(movableByBackground: movableByBackground)
    }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class SpaceJoiningView: NSView {
        let movableByBackground: Bool

        init(movableByBackground: Bool) {
            self.movableByBackground = movableByBackground
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior.insert(.moveToActiveSpace)
            if movableByBackground { window?.isMovableByWindowBackground = true }
        }
    }
}

import SwiftUI
import VocodrCore

enum SettingsPage: String, CaseIterable, Identifiable {
    case general
    case sound
    case voice
    case dictionary
    case models
    case about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .sound: "Sound"
        case .voice: "Voice"
        case .dictionary: "Dictionary"
        case .models: "Models"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .sound: "speaker.wave.2"
        case .voice: "waveform"
        case .dictionary: "character.book.closed"
        case .models: "square.stack.3d.down.right"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    static let windowID = "settings"

    let dictation: Dictation
    let voice: Voice
    let callMode: CallModeController
    let preferences: Preferences
    let devices: AudioDevices
    let microphone: Microphone
    let loginItem: LoginItem
    let library: ModelLibrary
    let updater: Updater
    @State private var page = SettingsPage.general

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(page: $page)
                .navigationSplitViewColumnWidth(170)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .nightForm()
                .navigationTitle(page.title)
        }
        .frame(width: 660, height: 520)
        .tint(Pedal.ember)
        .preferredColorScheme(.dark)
        .background(JoinsActiveSpace())
        .onDisappear { NSApp.demoteIfNoWindows() }
    }

    @ViewBuilder
    private var detail: some View {
        switch page {
        case .general:
            GeneralSettings(
                dictation: dictation, callMode: callMode, preferences: preferences, loginItem: loginItem,
                updater: updater)
        case .sound: SoundSettings(preferences: preferences, devices: devices, level: MicLevel(microphone: microphone))
        case .voice: VoiceSettings(voice: voice, preferences: preferences, library: library)
        case .dictionary: DictionarySettings(preferences: preferences)
        case .models: ModelsSettings(library: library, dictation: dictation, voice: voice)
        case .about: AboutSettings(catalog: library.catalog)
        }
    }
}

// Brings the Settings window to the Space the person is on when it opens again, instead of
// switching to the Space where it was last closed.
private struct JoinsActiveSpace: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        SpaceJoiningView()
    }

    func updateNSView(_ view: NSView, context: Context) {}

    private final class SpaceJoiningView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.collectionBehavior.insert(.moveToActiveSpace)
        }
    }
}

private struct GeneralSettings: View {
    let dictation: Dictation
    let callMode: CallModeController
    @Bindable var preferences: Preferences
    let loginItem: LoginItem
    @Bindable var updater: Updater

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    ShortcutRecorder(
                        label: "Talk shortcut",
                        current: preferences.talkShortcut,
                        pause: pauseAllHotkeys,
                        resume: resumeAllHotkeys,
                        rebind: { shortcut in
                            let bound = dictation.rebind(to: shortcut)
                            callMode.resumeHotkey()
                            return bound
                        })
                } label: {
                    Text("Talk shortcut")
                    Text("Hold to talk, tap to toggle")
                }
                Toggle(isOn: $preferences.tapsOnListen) {
                    Text("Haptic tap")
                    Text("When listening starts and stops")
                }
            }
            Section {
                LabeledContent {
                    ShortcutRecorder(
                        label: "Call Mode shortcut",
                        current: preferences.callShortcut,
                        pause: pauseAllHotkeys,
                        resume: resumeAllHotkeys,
                        rebind: { shortcut in
                            let bound = callMode.rebind(to: shortcut)
                            dictation.resumeHotkey()
                            return bound
                        })
                } label: {
                    Text("Call Mode shortcut")
                    Text("Hands-free conversation with barge-in")
                }
                Picker("End-of-turn pause", selection: $preferences.callPause) {
                    ForEach(CallPause.allCases) { pause in
                        Text(pause.label).tag(pause)
                    }
                }
            }
            Section {
                Toggle(
                    "Open at login",
                    isOn: Binding(
                        get: { loginItem.state == .on || loginItem.state == .needsApproval },
                        set: { loginItem.set($0) }
                    ))
                loginStatus
            }
            Section {
                Toggle(isOn: $preferences.addsVoiceLine) {
                    Text("Add the voice line to every paste")
                    Text(PasteText.voiceLine)
                }
                Toggle(isOn: $preferences.sendsAfterPasting) {
                    Text("Send after pasting")
                    Text("Counts down 3 seconds, then presses Return. Esc stops it.")
                }
            }
            if updater.isAvailable {
                Section {
                    Toggle("Check for updates automatically", isOn: $updater.automaticallyChecksForUpdates)
                    Toggle("Download updates automatically", isOn: $updater.automaticallyDownloadsUpdates)
                        .disabled(!updater.automaticallyChecksForUpdates)
                    Button("Check for Updates…") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                }
            }
        }
        .onAppear { loginItem.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
    }

    @ViewBuilder
    private var loginStatus: some View {
        switch loginItem.state {
        case .needsApproval:
            LabeledContent("Needs approval in System Settings › General › Login Items") {
                Button("Open Login Items") { loginItem.openSystemSettings() }
            }
            .foregroundStyle(.orange)
        case .on, .off:
            EmptyView()
        }
        if let problem = loginItem.problem {
            Text(problem)
                .foregroundStyle(.red)
        }
    }

    private func pauseAllHotkeys() {
        dictation.pauseHotkey()
        callMode.pauseHotkey()
    }

    private func resumeAllHotkeys() {
        dictation.resumeHotkey()
        callMode.resumeHotkey()
    }
}

private struct SoundSettings: View {
    @Bindable var preferences: Preferences
    @Bindable var devices: AudioDevices
    @State var level: MicLevel
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Form {
            Section {
                DevicePicker(title: "Microphone", route: devices.microphones, selection: $devices.microphoneSelection)
                LabeledContent("Level") { meter }
            } footer: {
                if let standIn {
                    Text(standIn)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                DevicePicker(title: "Speaker", route: devices.speakers, selection: $devices.speakerSelection)
                Toggle("Play a click when listening starts", isOn: $preferences.playsListenClick)
            }
        }
        .onChange(of: appearsActive, initial: true) { appearsActive ? level.start() : level.stop() }
        .onDisappear { level.stop() }
    }

    // Why the microphone in use is not the system default.
    private var standIn: String? {
        let route = devices.microphones
        guard route.selection == nil, let used = route.defaultChoice, let systemDefault = route.systemDefault,
            used != systemDefault
        else { return nil }
        return "\(systemDefault.name) would switch to call quality while you talk, so Vocodr listens with "
            + "\(used.name). Pick \(systemDefault.name) above to use it anyway."
    }

    @ViewBuilder
    private var meter: some View {
        switch level.state {
        case .running, .off:
            ProgressView(value: level.level)
                .frame(width: 180)
                .accessibilityLabel("Microphone level")
                .accessibilityValue("\(Int(level.level * 100)) percent")
        case .notAllowed:
            Text("Allow the microphone to see the level")
                .foregroundStyle(.secondary)
        }
    }
}

private struct VoiceSettings: View {
    let voice: Voice
    let preferences: Preferences
    let library: ModelLibrary

    var body: some View {
        Form {
            Section {
                PedalDeck(voice: voice, preferences: preferences, library: library)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                LabeledContent {
                    if let speaking = voice.speaking {
                        Button("Play a Sample") { voice.playSample(of: speaking) }
                            .disabled(voice.phase != .ready)
                    }
                } label: {
                    Text(voice.speaking?.name ?? "No voice")
                    if let notice = voice.notice {
                        Text(notice)
                    }
                }
            }
        }
    }
}

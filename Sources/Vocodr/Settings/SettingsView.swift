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
    @State private var page: SettingsPage
    @Environment(\.colorScheme) private var colorScheme

    init(
        dictation: Dictation, voice: Voice, callMode: CallModeController, preferences: Preferences,
        devices: AudioDevices, microphone: Microphone, loginItem: LoginItem, library: ModelLibrary,
        updater: Updater, page: SettingsPage = .general
    ) {
        self.dictation = dictation
        self.voice = voice
        self.callMode = callMode
        self.preferences = preferences
        self.devices = devices
        self.microphone = microphone
        self.loginItem = loginItem
        self.library = library
        self.updater = updater
        _page = State(initialValue: page)
    }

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
        .tint(colorScheme == .dark ? Pedal.ember : Pedal.inkEmber)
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
        case .sound: SoundSettings(preferences: preferences, devices: devices, microphone: microphone)
        case .voice: VoiceSettings(voice: voice, preferences: preferences, library: library)
        case .dictionary: DictionarySettings(preferences: preferences)
        case .models: ModelsSettings(library: library, dictation: dictation, voice: voice)
        case .about: AboutSettings(catalog: library.catalog)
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
                talkAndDraw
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
                Picker("End-of-turn pause", selection: $preferences.callPace) {
                    ForEach(CallPace.allCases) { pace in
                        Text(pace.label).tag(pace)
                    }
                }
            }
            LookSettings(preferences: preferences)
            Section {
                openAtLogin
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

    private var openAtLogin: some View {
        Toggle(
            "Open at login",
            isOn: Binding(
                get: { loginItem.state == .on || loginItem.state == .needsApproval },
                set: { loginItem.set($0) }
            ))
    }

    private var talkAndDraw: some View {
        Toggle(isOn: $preferences.talkAndDraw) {
            Text("Talk and draw")
            Text(
                "Draw on screen with \(Shortcut.draw.label). Needs Screen Recording. Photos go to the agent and may reach its model provider; kept for 24 hours."
            )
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
    let microphone: Microphone
    @State private var level: MicLevel?
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        Form {
            Section {
                DevicePicker(title: "Microphone", route: devices.microphones, selection: $devices.microphoneSelection)
                LabeledContent("Level") { SoundMeter(level: level) }
            } footer: {
                if let standIn {
                    Text(standIn)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                DevicePicker(title: "Speaker", route: devices.speakers, selection: $devices.speakerSelection)
                Toggle(isOn: $preferences.playsSounds) {
                    Text("Play sounds")
                    Text("When listening starts and when a reply is on its way")
                }
            }
        }
        .onChange(of: appearsActive, initial: true) {
            if appearsActive {
                let watcher = level ?? MicLevel(microphone: microphone)
                level = watcher
                watcher.start()
            } else {
                level?.stop()
            }
        }
        .onDisappear { level?.stop() }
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
}

private struct SoundMeter: View {
    let level: MicLevel?

    var body: some View {
        if level?.state == .notAllowed {
            Text("Allow the microphone to see the level")
                .foregroundStyle(.secondary)
        } else {
            ProgressView(value: level?.level ?? 0)
                .frame(width: 180)
                .accessibilityLabel("Microphone level")
                .accessibilityValue("\(Int((level?.level ?? 0) * 100)) percent")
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

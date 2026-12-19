import SwiftUI
import VocodrCore

enum SettingsPage: String, CaseIterable, Identifiable {
    case general
    case sound
    case voice
    case models
    case about

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "General"
        case .sound: "Sound"
        case .voice: "Voice"
        case .models: "Models"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .sound: "speaker.wave.2"
        case .voice: "waveform"
        case .models: "square.stack.3d.down.right"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    static let windowID = "settings"

    let dictation: Dictation
    let voice: Voice
    let preferences: Preferences
    let devices: AudioDevices
    let microphone: Microphone
    let loginItem: LoginItem
    let library: ModelLibrary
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
        .onDisappear {
            if !NSApp.windows.contains(where: { $0.identifier == SetupPresenter.windowID && $0.isVisible }) {
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch page {
        case .general: GeneralSettings(dictation: dictation, preferences: preferences, loginItem: loginItem)
        case .sound: SoundSettings(preferences: preferences, devices: devices, level: MicLevel(microphone: microphone))
        case .voice: VoiceSettings(voice: voice, preferences: preferences, library: library)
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
    @Bindable var preferences: Preferences
    let loginItem: LoginItem

    var body: some View {
        Form {
            Section {
                LabeledContent {
                    ShortcutRecorder(dictation: dictation, current: preferences.talkShortcut)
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

private struct AboutSettings: View {
    let catalog: Catalog
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(nsImage: NSApp.applicationIconImage)
                        .resizable()
                        .frame(width: 64, height: 64)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Vocodr").font(.title2.weight(.semibold))
                        Text("Version \(version) (\(build))").foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Section {
                license("FluidAudio", project: "https://github.com/FluidInference/FluidAudio", license: "Apache-2.0")
                ForEach(catalog.models.filter { !$0.sources.isEmpty }) { entry in
                    license(
                        entry.name, project: "https://huggingface.co/\(entry.sources[0].repo)", license: entry.license)
                }
            } header: {
                NightHeader(text: "Licenses")
            }
        }
    }

    private static let licenseURLs = [
        "Apache-2.0": "https://www.apache.org/licenses/LICENSE-2.0",
        "CC-BY-4.0": "https://creativecommons.org/licenses/by/4.0/",
        "MIT": "https://opensource.org/license/mit",
    ]

    private func license(_ name: String, project: String, license: String) -> some View {
        LabeledContent(name) {
            HStack {
                if let url = URL(string: project) {
                    Link("Project", destination: url)
                        .accessibilityLabel("\(name) project page")
                }
                if let url = Self.licenseURLs[license].flatMap(URL.init(string:)) {
                    Link(license, destination: url)
                        .accessibilityLabel("\(name) license, \(license)")
                }
            }
            .foregroundStyle(Pedal.ember)
        }
    }
}

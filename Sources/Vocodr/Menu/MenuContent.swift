import AppKit
import SwiftUI
import VocodrCore

struct MenuContent: View {
    let dictation: Dictation
    let voice: Voice
    let callMode: CallModeController
    let preferences: Preferences
    let library: ModelLibrary
    @Bindable var devices: AudioDevices
    let setup: SetupPresenter
    let updater: Updater
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let status = StatusLine(
            dictation: callMode.isListening ? .recording : dictation.status, voice: voice.phase, notice: voice.notice,
            isSpeaking: voice.isSpeaking, isMuted: callMode.isMuted)
        Label {
            Text(verbatim: "")
        } icon: {
            Image(nsImage: Logo.header(status))
        }
        .accessibilityLabel("Vocodr, \(status.text)")
        Text("Hold or tap \(preferences.talkShortcut.label) to talk")
            .font(.caption)
        Button(callMode.isActive ? "End Call Mode" : "Start Call Mode") { callMode.toggle() }
            .badge(Text(preferences.callShortcut.label))
        if callMode.isActive {
            Button(callMode.isMuted ? "Unmute Microphone" : "Mute Microphone") { callMode.toggleMute() }
                .badge(Text(Shortcut.mute.label))
            Button(callMode.lock.map { "Unlock from \($0.label)" } ?? "Lock to Focused Field") { callMode.toggleLock() }
        }
        if voice.isSpeaking {
            // The pill's own Escape hotkey stops speech; the badge only names it, so the menu shows
            // "esc" and not the ⎋ glyph a key equivalent draws.
            Button("Stop Speaking") { voice.stop() }
                .badge(Text("esc"))
        }
        if dictation.canPasteLast {
            Button("Paste Last Dictation") { dictation.pasteLast() }
        }
        Toggle(
            "Voice Cue for Agents",
            isOn: Binding(get: { preferences.addsVoiceLine }, set: { preferences.addsVoiceLine = $0 }))
        Divider()
        voicePicker
        DevicePicker(
            title: "Microphone", route: devices.microphones, selection: $devices.microphoneSelection,
            showsCurrent: true)
        DevicePicker(
            title: "Speaker", route: devices.speakers, selection: $devices.speakerSelection, showsCurrent: true)
        Divider()
        if preferences.look == .square {
            Button(preferences.squareStaysOnScreen ? "Hide Floating Square" : "Show Floating Square") {
                preferences.squareStaysOnScreen.toggle()
            }
        } else if preferences.pillPosition != nil {
            Button("Reset Pill Position") { preferences.pillPosition = nil }
        }
        if updater.isAvailable {
            let label = updater.availableUpdateVersion.map { "Update Available (v\($0))…" } ?? "Check for Updates…"
            Button(label) { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        }
        Button("Setup…") { setup.show() }
        Button("Quick Guide…") { openWindow.openAndActivate(id: QuickGuideView.windowID) }
        Button("Settings…") { openWindow.openAndActivate(id: SettingsView.windowID) }
            .keyboardShortcut(",")
        Button("Quit Vocodr") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    // The downloaded voices, with the pick under the title even while another voice stands in. With
    // none downloaded it leads to Settings: a picker row there would save an empty pick.
    @ViewBuilder
    private var voicePicker: some View {
        let voices = library.catalog.entries(of: .voice)
        let ready = voices.filter(library.isReady)
        if ready.isEmpty {
            Menu("Voice") {
                Button("Download a voice in Settings…") { openWindow.openAndActivate(id: SettingsView.windowID) }
            }
        } else {
            Picker(selection: Binding(get: { preferences.voiceModel }, set: { voice.use($0) })) {
                ForEach(ready) { entry in
                    Text(entry.name).tag(entry.id)
                }
            } label: {
                Text("Voice")
                if let pick = voices.first(where: { $0.id == preferences.voiceModel }) {
                    Text(pick.name)
                }
            }
        }
    }
}

/// The knob in the menu bar, at the frame `MenuBarKnob` picks.
struct MenuBarLabel: View {
    let knob: MenuBarKnob
    let isListening: Bool
    let isSpeaking: Bool
    let setup: SetupPresenter
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Image(nsImage: knob.frame.map { Logo.menuBarSweep[$0] } ?? Logo.menuBar)
            .accessibilityLabel(isListening ? "Vocodr, listening" : isSpeaking ? "Vocodr, speaking" : "Vocodr")
            .onAppear {
                setup.onOpenSettings = { openWindow(id: SettingsView.windowID) }
            }
    }
}

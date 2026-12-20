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
            dictation: callMode.isActive ? .recording : dictation.status, voice: voice.phase, notice: voice.notice,
            isSpeaking: voice.isSpeaking)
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
        if preferences.pillPosition != nil {
            Button("Reset Pill Position") { preferences.pillPosition = nil }
        }
        if updater.isAvailable {
            let label = updater.availableUpdateVersion.map { "Update Available (v\($0))…" } ?? "Check for Updates…"
            Button(label) { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        }
        Button("Setup…") { setup.show() }
        Button("Settings…") {
            // A menu bar app may not take focus from the front app; a regular app may.
            // SettingsView turns the Dock icon off again when the window closes.
            NSApp.setActivationPolicy(.regular)
            openWindow(id: SettingsView.windowID)
            Task { NSApp.activate() }
        }
        .keyboardShortcut(",")
        Button("Quit Vocodr") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    // The downloaded voices, with the pick under the title even while another voice stands in.
    private var voicePicker: some View {
        let voices = library.catalog.entries(of: .voice)
        let ready = voices.filter(library.isReady)
        return Picker(selection: Binding(get: { preferences.voiceModel }, set: { voice.use($0) })) {
            if ready.isEmpty {
                Text("Download a voice in Settings…").tag("")
            } else {
                ForEach(ready) { entry in
                    Text(entry.name).tag(entry.id)
                }
            }
        } label: {
            Text("Voice")
            if let pick = voices.first(where: { $0.id == preferences.voiceModel }) {
                Text(pick.name)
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

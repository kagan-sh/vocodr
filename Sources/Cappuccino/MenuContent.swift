import AppKit
import CappuccinoCore
import SwiftUI

struct MenuContent: View {
    let dictation: Dictation
    let voice: Voice
    let preferences: Preferences
    let library: ModelLibrary
    @Bindable var devices: AudioDevices
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        let status = StatusLine(dictation: dictation.status, voice: voice.phase, notice: voice.notice, isSpeaking: voice.isSpeaking)
        Label { Text("Cappuccino") } icon: { Image(nsImage: Logo.color) }
        Label { Text(status.text) } icon: { Image(nsImage: status.dot) }
            .accessibilityLabel("Status: \(status.text)")
        Divider()
        dictationButton
        Button("Stop Speaking") { voice.stop() }
            .disabled(!voice.isSpeaking)
        Divider()
        DevicePicker(title: "Microphone", route: devices.microphones, selection: $devices.microphoneSelection)
        DevicePicker(title: "Speaker", route: devices.speakers, selection: $devices.speakerSelection)
        voicePicker
        if voice.speaking?.qualitySteps == true {
            VoiceQualityPicker(preferences: preferences)
        }
        Divider()
        Button("Settings…") {
            // A menu bar app may not take focus from the front app; a regular app may.
            // SettingsView turns the Dock icon off again when the window closes.
            NSApp.setActivationPolicy(.regular)
            openWindow(id: SettingsView.windowID)
            Task { NSApp.activate() }
        }
        .keyboardShortcut(",")
        Button("About Cappuccino") {
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(nil)
        }
        Button("Quit Cappuccino") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    /// The downloaded voices; the pick shows even while it falls back.
    private var voicePicker: some View {
        Picker("Voice", selection: Binding(get: { preferences.voiceModel }, set: { voice.use($0) })) {
            ForEach(library.catalog.entries(of: .voice).filter(library.isReady)) { entry in
                Text(entry.name).tag(entry.id)
            }
        }
    }

    private var dictationButton: some View {
        Button(dictation.status == .recording ? "Stop Dictation" : "Start Dictation") { dictation.toggle() }
            .keyboardShortcut(KeyNames.keyboardShortcut(for: preferences.talkShortcut))
            .disabled(!dictation.canToggle)
    }
}

/// The template cup in the menu bar.
struct MenuBarLabel: View {
    let pulse: MenuBarPulse
    let isListening: Bool

    var body: some View {
        Image(nsImage: Logo.menuBar(opacity: pulse.opacity))
            .accessibilityLabel(isListening ? "Cappuccino, listening" : "Cappuccino")
    }
}

/// Pulses the menu bar cup while Cappuccino listens or speaks; still with Reduce Motion on.
/// A menu bar label runs no tasks or animations of its own, so the pulse lives here.
@MainActor
@Observable
final class MenuBarPulse {
    private(set) var opacity: CGFloat = 1
    @ObservationIgnored private let isBusy: @MainActor () -> Bool
    @ObservationIgnored private var task: Task<Void, Never>?

    init(isBusy: @escaping @MainActor () -> Bool) {
        self.isBusy = isBusy
        follow()
    }

    private func follow() {
        let busy = withObservationTracking(isBusy) { [weak self] in
            Task { @MainActor in self?.follow() }
        }
        guard busy != (task != nil) else { return }
        task?.cancel()
        task = busy ? Task { [weak self] in await self?.run() } : nil
        if !busy { opacity = 1 }
    }

    private func run() async {
        let frames = 24
        var frame = 0
        while !Task.isCancelled {
            opacity = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
                ? 1 : 0.65 + 0.35 * cos(2 * .pi * CGFloat(frame) / CGFloat(frames))
            frame = (frame + 1) % frames
            try? await Task.sleep(for: .milliseconds(1400 / frames))
        }
    }
}

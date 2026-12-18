import AppKit
import CappuccinoCore
import OSLog
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let voice = Voice()
    lazy var dictation = Dictation(voice: voice)

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGPIPE, SIG_IGN)
        listenForAgents()
        dictation.start()
        voice.start()
    }

    private func listenForAgents() {
        let commands = AgentCommands(voice: voice, dictation: dictation)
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
        MenuBarExtra("Cappuccino", systemImage: "cup.and.saucer") {
            Text(delegate.dictation.status.text)
            Text("Hold \(Shortcut.talk.label) to talk, tap to toggle")
            Divider()
            Text(voiceLabel)
            Picker("Voice Quality", selection: Bindable(delegate.voice).steps) {
                ForEach(Voice.stepChoices, id: \.self) { Text(stepLabel($0)).tag($0) }
            }
            Button("Stop Speaking") { delegate.voice.stop() }
                .disabled(!delegate.voice.isSpeaking)
            Divider()
            Button("Quit Cappuccino") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
    }

    private func stepLabel(_ steps: Int) -> String {
        switch steps {
        case Voice.stepChoices.first: "\(steps) steps (fastest)"
        case Voice.stepChoices.last: "\(steps) steps (cleanest)"
        default: "\(steps) steps"
        }
    }

    private var voiceLabel: String {
        switch delegate.voice.phase {
        case .loading: "Voice: loading…"
        case .ready: delegate.voice.isSpeaking ? "Voice: speaking" : "Voice: ready"
        case .failed(let reason): "Voice: \(reason)"
        }
    }
}

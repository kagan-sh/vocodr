import AppKit
import CappuccinoCore
import SwiftUI

/// Click, then type a new talk shortcut. Esc cancels. The live hotkey is paused meanwhile,
/// so typing the current shortcut does not start dictation.
struct ShortcutRecorder: View {
    let dictation: Dictation
    let current: Shortcut
    @State private var isRecording = false
    @State private var problem: String?
    @State private var keys = KeyCapture()
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Button(isRecording ? "Type a shortcut…" : current.label) {
                isRecording ? cancel() : record()
            }
            .accessibilityLabel("Talk shortcut")
            .accessibilityValue(isRecording ? "Recording, type a shortcut or press Escape" : current.label)
            .accessibilityHint("Click, then type a new shortcut")
            if let problem {
                Text(problem)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onDisappear { if isRecording { cancel() } }
        .onChange(of: appearsActive) { _, active in if !active, isRecording { cancel() } }
    }

    private func record() {
        problem = nil
        isRecording = true
        dictation.pauseHotkey()
        keys.start { event in
            if event.keyCode == 53, event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                return cancel()
            }
            guard let key = KeyNames.name(for: event) else { return }
            do throws(ShortcutRefusal) {
                let shortcut = try Shortcut(keyCode: UInt32(event.keyCode), key: key, modifiers: modifiers(of: event))
                finish(with: shortcut)
            } catch {
                problem = error.message
            }
        }
    }

    private func finish(with shortcut: Shortcut) {
        keys.stop()
        isRecording = false
        if !dictation.rebind(to: shortcut) {
            problem = "\(shortcut.label) is taken by another app."
        }
    }

    private func cancel() {
        keys.stop()
        isRecording = false
        dictation.resumeHotkey()
    }

    private func modifiers(of event: NSEvent) -> ShortcutModifiers {
        let flags = event.modifierFlags
        let pairs: [(NSEvent.ModifierFlags, ShortcutModifiers)] = [
            (.control, .control), (.option, .option), (.shift, .shift), (.command, .command),
        ]
        return pairs.filter { flags.contains($0.0) }.reduce(into: ShortcutModifiers()) { $0.insert($1.1) }
    }
}

/// Key presses in Cappuccino's own windows, swallowed while recording.
@MainActor
private final class KeyCapture {
    private var monitor: Any?

    func start(_ onKey: @escaping (NSEvent) -> Void) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            onKey(event)
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }
}

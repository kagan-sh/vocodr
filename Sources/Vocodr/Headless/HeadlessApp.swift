#if DEBUG
    import AppKit
    import AVFoundation
    import Darwin
    import Foundation
    import Observation
    import SwiftUI
    import VocodrCore

    final class HeadlessEvents: @unchecked Sendable {
        private let lock = NSLock()
        private let start = ContinuousClock.now
        private var entries: [[String: Any]] = []

        func add(_ type: String, _ fields: [String: Any] = [:]) {
            var entry = fields
            entry["type"] = type
            let elapsed = ContinuousClock.now - start
            entry["at"] = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            lock.lock()
            entries.append(entry)
            lock.unlock()
        }

        func all() -> [[String: Any]] {
            lock.lock()
            defer { lock.unlock() }
            return entries
        }
    }

    @MainActor
    final class Headless {
        static let shared = Headless()
        static var isActive: Bool { ProcessInfo.processInfo.environment["VOCODR_HEADLESS"] != nil }

        let events: HeadlessEvents
        let keys: HeadlessKeys
        let desktop = HeadlessDesktop()
        let speech: RecordedSpeech
        let defaults: UserDefaults
        let pasteboard: NSPasteboard
        let audio = HeadlessAudio()
        let hearing = HeadlessHearing()
        let annotationSurface: HeadlessAnnotationSurface
        weak var delegate: AppDelegate?
        weak var square: SquareWindow?
        private var control: HeadlessControl?
        private var observer: Task<Void, Never>?
        private var seenSpeaking = false
        private var seenState: SpeakingState?
        private var seenNotice: String?
        private var seenPill: Pill?

        init() {
            let events = HeadlessEvents()
            self.events = events
            keys = HeadlessKeys(events: events)
            speech = RecordedSpeech(events: events)
            annotationSurface = HeadlessAnnotationSurface(events: events)
            pasteboard = NSPasteboard(name: NSPasteboard.Name("sh.kagan.vocodr.headless.\(getpid())"))
            if let suite = ProcessInfo.processInfo.environment["VOCODR_HEADLESS_SUITE"] {
                defaults = UserDefaults(suiteName: suite) ?? .standard
            } else {
                defaults = .standard
            }
        }

        static func run() async {
            let app = NSApplication.shared
            app.setActivationPolicy(.prohibited)
            let shared = Self.shared
            Hotkey.binding = { id, onEdge in shared.keys.make(id: id, onEdge: onEdge) }
            DesktopHost.shared.current = shared.desktop
            HeadlessPanel.isActive = true
            shared.desktop.pasteboard = shared.pasteboard
            shared.desktop.events = shared.events
            Microphone.accessOverride = { .allowed }
            Microphone.requestOverride = { true }
            Microphone.captureFactory = { tap, _ in
                FileMicrophoneCapture(tap: tap, audio: shared.audio, events: shared.events)
            }
            Haptics.perform = { pattern in shared.events.add("haptic", ["pattern": "\(pattern)"]) }
            Announcement.post = { message in shared.events.add("announce", ["text": message]) }
            let classAsSwiftUIStartsIt: NSObject.Type = AppDelegate.self
            guard let delegate = classAsSwiftUIStartsIt.init() as? AppDelegate else { exit(1) }
            shared.delegate = delegate
            app.delegate = delegate
            let parent = getppid()
            Task.detached {
                while true {
                    try? await Task.sleep(for: .milliseconds(200))
                    if getppid() != parent { exit(0) }
                }
            }
            app.finishLaunching()
            shared.start()
            app.run()
            exit(0)
        }

        func makeEngine() -> any SpeechEngine {
            ScriptedSpeechEngine(events: events)
        }

        func makeTranscriber(_ pick: CatalogEntry, _ vad: CatalogEntry) async throws -> any Transcribing {
            if ModelLibrary.folders.isComplete(pick), ModelLibrary.folders.isComplete(vad) {
                return try await Transcriber.load(pick, vad: vad)
            }
            return ScriptedTranscriber(events: events, hearing: hearing)
        }

        private func start() {
            control = try? HeadlessControl(path: ProcessInfo.processInfo.environment["VOCODR_HEADLESS"] ?? "")
            observer = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    self?.sample()
                    try? await Task.sleep(for: .milliseconds(10))
                }
            }
        }

        func sample() {
            guard let delegate else { return }
            let speaking = delegate.voice.isSpeaking
            let state = delegate.voice.speakingState
            if speaking != seenSpeaking || state != seenState {
                seenSpeaking = speaking
                seenState = state
                var fields: [String: Any] = ["speaking": speaking]
                if let state {
                    fields["from"] = state.speaker.from ?? ""
                    fields["color"] = state.speaker.resolvedColor?.hex ?? ""
                    fields["queued"] = state.queued
                }
                events.add("speaking", fields)
            }
            let notice = delegate.voice.notice
            if notice != seenNotice {
                seenNotice = notice
                events.add("notice", ["text": notice ?? ""])
            }
            let pill = delegate.pill.pill
            if pill != seenPill {
                seenPill = pill
                events.add("pill", ["state": Self.pillLabel(pill), "announcement": pill.announcement ?? ""])
            }
        }

        func state() -> [String: Any] {
            sample()
            guard let delegate else { return ["ok": false, "error": "not started"] }
            let preferences = delegate.preferences
            var result: [String: Any] = [
                "ok": true,
                "look": preferences.look.rawValue,
                "squareColor": preferences.squareColor.rawValue,
                "squareSize": preferences.squareSize.rawValue,
                "squareStaysOnScreen": preferences.squareStaysOnScreen,
                "squareShowsWords": preferences.squareShowsWords,
                "voiceModel": preferences.voiceModel,
                "pill": Self.pillLabel(delegate.pill.pill),
                "displayedPill": Self.pillLabel(delegate.pill.displayedPill),
                "morphs": delegate.pill.morphs,
                "announcement": delegate.pill.pill.announcement ?? "",
                "voice": voiceState(delegate.voice),
                "talkAndDraw": preferences.talkAndDraw,
                "dictation": dictationState(delegate.dictation),
                "call": callState(delegate.callMode),
                "annotation": [
                    "drawing": delegate.annotation.isDrawing,
                    "photos": delegate.annotation.status.photoCount,
                ],
                "microphone": ["samples": delegate.microphone.sampleCount],
                "kept": delegate.dictation.kept.entries.map {
                    ["label": $0.take.label, "photos": $0.take.photos.count]
                },
            ]
            if let square { result["square"] = squareState(square) }
            return result
        }

        private func dictationState(_ dictation: Dictation) -> [String: Any] {
            let status: String =
                switch dictation.status {
                case .loading: "loading"
                case .ready: "ready"
                case .starting: "starting"
                case .recording: "recording"
                case .transcribing: "transcribing"
                case .sending(let left): "sending:\(left)"
                case .notice(let message): "notice:\(message)"
                case .failed(let reason): "failed:\(reason)"
                }
            return [
                "status": status, "isListening": dictation.status.isListening,
                "isTranscribing": dictation.isTranscribing, "canPasteKept": dictation.canPasteKept,
                "outputMode": dictation.outputMode == .dub ? "dub" : "text",
                "loaded": dictation.loadedTranscriber != nil,
            ]
        }

        private func callState(_ callMode: CallModeController) -> [String: Any] {
            var result: [String: Any] = [
                "active": callMode.isActive, "muted": callMode.isMuted, "lock": callMode.lock?.label ?? "",
            ]
            if let phase = callMode.phase { result["phase"] = Self.callLabel(phase) }
            return result
        }

        private func voiceState(_ voice: Voice) -> [String: Any] {
            var result: [String: Any] = [
                "isSpeaking": voice.isSpeaking, "queued": voice.queued, "notice": voice.notice ?? "",
                "speaking": voice.speaking?.id ?? "",
            ]
            switch voice.phase {
            case .loading: result["phase"] = "loading"
            case .ready: result["phase"] = "ready"
            case .failed(let reason): result["phase"] = "failed:\(reason)"
            }
            if let state = voice.speakingState {
                result["from"] = state.speaker.from ?? ""
                result["color"] = state.speaker.resolvedColor?.hex ?? ""
                result["queued"] = state.queued
            }
            return result
        }

        private func squareState(_ square: SquareWindow) -> [String: Any] {
            let view = square.headlessView
            let panel = square.headlessPanel
            return [
                "face": square.headlessFace.map(Self.faceLabel) ?? "none",
                "pill": Self.pillLabel(square.headlessPill),
                "stays": square.headlessStays,
                "color": view.color.rawValue,
                "speaker": view.headlessSpeaker?.hex ?? "",
                "size": view.size.rawValue,
                "bodyWidth": view.bodySize.width,
                "bodyHeight": view.bodySize.height,
                "x": panel.frame.origin.x,
                "y": panel.frame.origin.y,
                "width": panel.frame.size.width,
                "height": panel.frame.size.height,
                "pillX": panel.pillFrame.origin.x,
                "pillY": panel.pillFrame.origin.y,
                "pillWidth": panel.pillFrame.size.width,
                "pillHeight": panel.pillFrame.size.height,
                "visible": panel.isVisible,
                "moving": panel.isMoving,
                "away": square.headlessAway,
            ]
        }

        static func pillLabel(_ pill: Pill) -> String {
            switch pill {
            case .idle: "idle"
            case .listening(let mode): "listening:\(mode == .dub ? "dub" : "text")"
            case .working(let mode): "working:\(mode == .dub ? "dub" : "text")"
            case .speaking(let state): "speaking:\(state.speaker.from ?? ""):\(state.queued)"
            case .call(let phase, _, let lock, _): "call:\(callLabel(phase)):\(lock?.label ?? "")"
            case .sending(let left): "sending:\(left)"
            case .message(let text): "message:\(text)"
            }
        }

        static func callLabel(_ phase: CallPhase) -> String {
            switch phase {
            case .listening: "listening"
            case .capturing: "capturing"
            case .thinking: "thinking"
            case .speaking: "speaking"
            case .muted: "muted"
            }
        }

        static func faceLabel(_ face: SquareFace) -> String {
            switch face {
            case .resting: "resting"
            case .hearing: "hearing"
            case .thinking: "thinking"
            case .speaking: "speaking"
            case .waiting: "waiting"
            case .muted: "muted"
            case .alert: "alert"
            }
        }
    }
#endif

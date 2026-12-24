import AppKit
import CoreGraphics
import OSLog
import Observation
import VocodrCore

@MainActor
@Observable
final class AnnotationSession {
    private enum Mode {
        case idle
        case take
        case finishing
        case call
    }

    private(set) var isDrawing = false
    private var ledger = AnnotationLedger()
    var marks: [Mark] { ledger.marks }
    var status: AnnotationStatus {
        AnnotationStatus(isDrawing: isDrawing, photoCount: ledger.marks.count)
    }

    @ObservationIgnored var onStartTake: (() -> Void)?
    @ObservationIgnored var onDrawingBegan: (() -> Void)?
    @ObservationIgnored var onDrawingEnded: (() -> Void)?
    @ObservationIgnored var onNotice: ((String) -> Void)?
    @ObservationIgnored var onAnnounce: ((String) -> Void)?
    @ObservationIgnored var keptPhotos: () -> Set<URL> = { [] }
    @ObservationIgnored private let preferences: Preferences
    @ObservationIgnored private let microphone: Microphone
    @ObservationIgnored private let surface: any AnnotationSurface
    @ObservationIgnored private var panels: [any AnnotationCanvas] = []
    @ObservationIgnored private var queue: [FinishedStroke] = []
    @ObservationIgnored private var inkLocations: [UUID: CGDirectDisplayID] = [:]
    @ObservationIgnored private var worker: Task<Void, Never>?
    @ObservationIgnored private var workerToken = 0
    @ObservationIgnored private var mode = Mode.idle
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var enabled = false
    @ObservationIgnored private lazy var drawKey = Hotkey(id: 7) { [weak self] edge, _ in
        guard edge == .press else { return }
        self?.drawKeyPressed()
    }
    @ObservationIgnored private let logger = Logger(subsystem: "sh.kagan.vocodr", category: "annotate")

    init(
        preferences: Preferences, microphone: Microphone, surface: (any AnnotationSurface)? = nil
    ) {
        self.preferences = preferences
        self.microphone = microphone
        self.surface = surface ?? LiveAnnotationSurface()
    }

    var hasScreenRecordingPermission: Bool { surface.hasPermission() }

    func requestScreenRecordingPermission() {
        _ = surface.requestPermission()
    }

    func start() {
        expire()
        followPreference()
    }

    func beginTake(drawing: Bool) {
        generation += 1
        mode = .take
        if drawing {
            enableDrawing(announce: true)
        } else {
            disableDrawing(announce: false)
        }
    }

    func finishTake() async -> [Mark] {
        mode = .finishing
        disableDrawing(announce: false)
        await waitForCaptures()
        let taken = ledger.drainMarks()
        mode = .idle
        return taken
    }

    func cancelTake() {
        generation += 1
        mode = .idle
        stopTaking()
    }

    func beginCall() {
        generation += 1
        mode = .call
        disableDrawing(announce: false)
    }

    func endCall() {
        generation += 1
        mode = .idle
        stopTaking()
    }

    func takeMarks() async -> [Mark] {
        let boundary = ledger.boundary()
        await waitForCaptures()
        return ledger.takeMarks(through: boundary)
    }

    func restoreMarks(_ marks: [Mark]) {
        ledger.restore(marks)
    }

    func settle(_ marks: [Mark]) {
        ledger.settle(marks)
    }

    func discard(_ marks: [Mark]) {
        ledger.settle(marks)
        delete(marks)
    }

    func turnDrawingOff() {
        guard isDrawing else { return }
        disableDrawing(announce: true)
    }

    @discardableResult
    func turnDrawingOn() -> Bool {
        guard !isDrawing else { return true }
        guard requestScreenPermission() else { return false }
        enableDrawing(announce: true)
        return true
    }

    func requestScreenPermission() -> Bool {
        if surface.hasPermission() { return true }
        _ = surface.requestPermission()
        onNotice?(AnnotationText.permission)
        return false
    }

    func undoLast() {
        guard isDrawing else { return }
        switch ledger.undoLast() {
        case .none: break
        case .pending(let id, _):
            queue.removeAll { $0.id == id }
            dismissInk(id)
        case .mark(let mark, let number):
            try? FileManager.default.removeItem(at: mark.photo)
            onAnnounce?(AnnotationText.removed(number))
        }
    }

    private func followPreference() {
        let next = withObservationTracking {
            preferences.talkAndDraw
        } onChange: { [weak self] in
            Task { @MainActor in self?.followPreference() }
        }
        guard next != enabled else { return }
        enabled = next
        guard next else {
            drawKey.unregister()
            if isDrawing { turnDrawingOff() }
            return
        }
        let status = drawKey.register(.draw)
        if status != noErr { logger.error("draw key is taken: \(status)") }
    }

    private func drawKeyPressed() {
        guard enabled else { return }
        switch mode {
        case .idle: onStartTake?()
        case .take, .call:
            if isDrawing { turnDrawingOff() } else { _ = turnDrawingOn() }
        case .finishing: break
        }
    }

    private func enableDrawing(announce: Bool) {
        guard !isDrawing else { return }
        isDrawing = true
        showPanels()
        onDrawingBegan?()
        if announce { onAnnounce?(AnnotationText.drawing(true)) }
    }

    private func disableDrawing(announce: Bool) {
        guard isDrawing || !panels.isEmpty else { return }
        let wasDrawing = isDrawing
        isDrawing = false
        for panel in panels { panel.close() }
        panels.removeAll()
        inkLocations.removeAll()
        if wasDrawing { onDrawingEnded?() }
        if announce, wasDrawing { onAnnounce?(AnnotationText.drawing(false)) }
    }

    private func showPanels() {
        panels = surface.panels(
            onSample: { [weak self] in self?.microphone.sampleCount ?? 0 },
            onStroke: { [weak self] stroke in self?.enqueue(stroke) })
    }

    private func stopTaking() {
        queue.removeAll()
        disableDrawing(announce: false)
        delete(ledger.drainMarks())
    }

    private func expire() {
        let keep = Set(ledger.marks.map(\.photo)).union(keptPhotos())
        AnnotationPhotos.removeExpired(in: AppPaths.photos, keeping: keep)
    }

    private func delete(_ marks: [Mark]) {
        for mark in marks { try? FileManager.default.removeItem(at: mark.photo) }
    }

    private func enqueue(_ stroke: FinishedStroke) {
        inkLocations[stroke.id] = stroke.displayID
        guard !AnnotationGeometry.isClick(stroke.points) else { return dismissInk(stroke.id) }
        queue.append(stroke)
        ledger.enqueue(stroke.id)
        guard worker == nil else { return }
        workerToken += 1
        let token = workerToken
        worker = Task { [weak self] in await self?.drainQueue(token: token) }
    }

    private func drainQueue(token: Int) async {
        while !queue.isEmpty, token == workerToken {
            let stroke = queue.removeFirst()
            await captureStroke(stroke, token: token)
        }
        if token == workerToken { worker = nil }
    }

    private func waitForCaptures() async {
        guard let worker else { return }
        let finished = await CaptureWait.finishes { await worker.value }
        guard !finished else { return }
        abandonPendingCaptures()
    }

    private func abandonPendingCaptures() {
        workerToken += 1
        worker?.cancel()
        worker = nil
        queue.removeAll()
        let failed = ledger.failAllPending()
        for id in failed { dismissInk(id) }
        if !failed.isEmpty { onNotice?(AnnotationText.captureFailed) }
    }

    private func captureStroke(_ stroke: FinishedStroke, token: Int) async {
        let generation = self.generation
        guard let number = ledger.beginCapture(stroke.id) else { return }
        let url = AppPaths.photos.appending(path: "photo-\(UUID().uuidString).png")
        guard let crop = AnnotationGeometry.crop(for: stroke.points, in: stroke.display, scale: stroke.scale) else {
            if ledger.fail(stroke.id) { fail(stroke) }
            return
        }
        do {
            try AnnotationPhotos.prepare(AppPaths.photos)
            expire()
            try await surface.capture(
                display: stroke.displayID, crop: crop, stroke: stroke, number: number, url: url)
            guard generation == self.generation, token == workerToken else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            guard ledger.finish(stroke.id, mark: Mark(sample: stroke.sample, photo: url, number: number)) else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            inkLocations.removeValue(forKey: stroke.id)
            if preferences.tapsOnListen {
                Haptics.perform(.alignment)
            }
            onAnnounce?(AnnotationText.taken(number))
        } catch {
            guard generation == self.generation, token == workerToken else {
                try? FileManager.default.removeItem(at: url)
                return
            }
            if ledger.fail(stroke.id) {
                fail(stroke)
            } else {
                try? FileManager.default.removeItem(at: url)
            }
        }
    }

    private func fail(_ stroke: FinishedStroke) {
        dismissInk(stroke.id)
        onNotice?(AnnotationText.captureFailed)
    }

    private func dismissInk(_ id: UUID) {
        guard let displayID = inkLocations.removeValue(forKey: id) else { return }
        panels.first { $0.displayID == displayID }?.dismiss(id)
    }
}

@MainActor
protocol AnnotationCanvas: AnyObject {
    var displayID: CGDirectDisplayID { get }
    func dismiss(_ id: UUID)
    func close()
}

extension DrawingPanel: AnnotationCanvas {}

@MainActor
protocol AnnotationSurface {
    func hasPermission() -> Bool
    func requestPermission() -> Bool
    func panels(
        onSample: @escaping () -> Int, onStroke: @escaping (FinishedStroke) -> Void
    ) -> [any AnnotationCanvas]
    func capture(
        display: CGDirectDisplayID, crop: AnnotationCrop, stroke: FinishedStroke, number: Int, url: URL
    ) async throws
}

struct LiveAnnotationSurface: AnnotationSurface {
    func hasPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    func requestPermission() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        _ = CGRequestScreenCaptureAccess()
        return false
    }

    func panels(
        onSample: @escaping () -> Int, onStroke: @escaping (FinishedStroke) -> Void
    ) -> [any AnnotationCanvas] {
        NSScreen.screens.map { screen in
            let panel = DrawingPanel(screen: screen)
            panel.onSample = onSample
            panel.onStroke = onStroke
            panel.orderFrontRegardless()
            return panel
        }
    }

    func capture(
        display: CGDirectDisplayID, crop: AnnotationCrop, stroke: FinishedStroke, number: Int, url: URL
    ) async throws {
        try await AnnotationCapture.take(
            display: display, crop: crop, stroke: stroke.points, number: number, url: url)
    }
}

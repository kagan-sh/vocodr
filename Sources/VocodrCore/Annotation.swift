import Foundation

public enum AnnotationText {
    public static let draw = "Draw"
    public static let drawHint = "⌥⇧D draw"
    public static let undo = "⌫ undo"
    public static let permission =
        "Allow Vocodr in Privacy & Security > Screen & System Audio Recording, then try again."
    public static let captureFailed = "Could not take the photo."

    public static func escape(sends: Bool) -> String {
        sends ? "esc sends" : "esc ends drawing"
    }

    public static func photos(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return "\(count) \(count == 1 ? "photo" : "photos")"
    }

    public static func drawing(_ isOn: Bool) -> String {
        isOn ? "Drawing on." : "Drawing off."
    }

    public static func taken(_ number: Int) -> String {
        "Photo \(number) taken."
    }

    public static func removed(_ number: Int) -> String {
        "Photo \(number) removed."
    }
}

public struct AnnotationStatus: Equatable, Sendable {
    public var isDrawing: Bool
    public var photoCount: Int

    public init(isDrawing: Bool = false, photoCount: Int = 0) {
        self.isDrawing = isDrawing
        self.photoCount = photoCount
    }

    public var photoLabel: String? {
        AnnotationText.photos(photoCount)
    }

    public var undoLabel: String? {
        isDrawing && photoCount > 0 ? AnnotationText.undo : nil
    }

    public var summary: String? {
        let parts = [isDrawing ? AnnotationText.draw : nil, photoLabel, undoLabel].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

public struct AnnotationCaptureBoundary: Equatable, Sendable {
    public let marks: [Mark]
    public let pending: [UUID]

    public init(marks: [Mark], pending: [UUID]) {
        self.marks = marks
        self.pending = pending
    }
}

public struct AnnotationLedger: Equatable, Sendable {
    public enum Undo: Equatable, Sendable {
        case pending(UUID, number: Int?)
        case mark(Mark, number: Int)
        case none
    }

    private struct Entry: Equatable, Sendable {
        let id: UUID?
        let mark: Mark
    }

    private struct Capturing: Equatable, Sendable {
        let id: UUID
        let number: Int
    }

    private var entries: [Entry] = []
    private var pending: [UUID] = []
    private var capturing: Capturing?
    private var taken: [Entry] = []

    public var marks: [Mark] {
        entries.map(\.mark)
    }

    public init() {}

    public func boundary() -> AnnotationCaptureBoundary {
        AnnotationCaptureBoundary(marks: marks, pending: pending)
    }

    public mutating func enqueue(_ id: UUID) {
        pending.append(id)
    }

    public mutating func beginCapture(_ id: UUID) -> Int? {
        guard pending.contains(id) else { return nil }
        let waiting =
            entries.map(\.mark.number) + taken.map(\.mark.number)
            + (capturing.map { [$0.number] } ?? [])
        let number = (waiting.max() ?? 0) + 1
        capturing = Capturing(id: id, number: number)
        return number
    }

    @discardableResult
    public mutating func finish(_ id: UUID, mark: Mark) -> Bool {
        guard let capturing, capturing.id == id, capturing.number == mark.number, pending.contains(id) else {
            return false
        }
        pending.removeAll { $0 == id }
        self.capturing = nil
        entries.append(Entry(id: id, mark: mark))
        return true
    }

    @discardableResult
    public mutating func fail(_ id: UUID) -> Bool {
        guard let capturing, capturing.id == id, pending.contains(id) else { return false }
        pending.removeAll { $0 == id }
        self.capturing = nil
        return true
    }

    public mutating func undoLast() -> Undo {
        if let id = pending.last {
            pending.removeLast()
            let number = capturing?.id == id ? capturing?.number : nil
            if capturing?.id == id { capturing = nil }
            return .pending(id, number: number)
        }
        guard let entry = entries.popLast() else { return .none }
        return .mark(entry.mark, number: entry.mark.number)
    }

    public mutating func takeMarks() -> [Mark] {
        let moved = entries
        entries.removeAll()
        taken.append(contentsOf: moved)
        return moved.map(\.mark)
    }

    public mutating func takeMarks(through boundary: AnnotationCaptureBoundary) -> [Mark] {
        let existing = Set(boundary.marks.map(\.photo))
        let pendingIDs = Set(boundary.pending)
        var moved: [Entry] = []
        entries.removeAll { entry in
            let match = existing.contains(entry.mark.photo) || (entry.id.map(pendingIDs.contains) ?? false)
            if match { moved.append(entry) }
            return match
        }
        taken.append(contentsOf: moved)
        return moved.map(\.mark)
    }

    public mutating func settle(_ marks: [Mark]) {
        for mark in marks {
            if let index = taken.firstIndex(where: { $0.mark == mark }) {
                taken.remove(at: index)
            }
        }
    }

    public mutating func restore(_ marks: [Mark]) {
        var restored: [Entry] = []
        for mark in marks {
            if let index = taken.firstIndex(where: { $0.mark == mark }) {
                restored.append(taken.remove(at: index))
            } else {
                restored.append(Entry(id: nil, mark: mark))
            }
        }
        entries.insert(contentsOf: restored, at: 0)
    }

    public mutating func drainMarks() -> [Mark] {
        let result = entries.map(\.mark)
        entries.removeAll()
        pending.removeAll()
        capturing = nil
        taken.removeAll()
        return result
    }

    public mutating func failAllPending() -> [UUID] {
        let failed = pending
        pending.removeAll()
        capturing = nil
        return failed
    }
}

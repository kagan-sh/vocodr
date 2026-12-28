import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import VocodrCore

struct AnnotationClockTests {
    @Test func clockNeverGoesBackAcrossTrimDrainAndReopen() {
        var clock = SampleClock()
        clock.append(10)
        clock.append(4)
        clock.dropFirst(5)
        #expect(clock.total == 14)
        #expect(clock.start == 5)
        #expect(clock.drain() == 5)
        #expect(clock.start == 14)
        clock.reset()
        clock.append(3)
        #expect(clock.total == 17)
        #expect(clock.start == 14)
        clock.append(-2)
        #expect(clock.total == 17)
        clock.dropFirst(99)
        #expect(clock.start == 17)
    }
}

struct AnnotationLedgerTests {
    @Test func undoRemovesTheNewestStrokeEvenWhileItIsQueuedOrCaptured() throws {
        var ledger = AnnotationLedger()
        let first = UUID()
        let second = UUID()
        let third = UUID()
        ledger.enqueue(first)
        let firstNumber = ledger.beginCapture(first)
        let finishedFirst = ledger.finish(
            first, mark: Mark(sample: 10, photo: URL(filePath: "/tmp/one.png"), number: 1))
        #expect(firstNumber == 1)
        #expect(finishedFirst)
        ledger.enqueue(second)
        let secondNumber = ledger.beginCapture(second)
        ledger.enqueue(third)
        let removedThird = ledger.undoLast()
        #expect(secondNumber == 2)
        #expect(removedThird == .pending(third, number: nil))
        #expect(ledger.marks.map(\.photo) == [URL(filePath: "/tmp/one.png")])
        let removedSecond = ledger.undoLast()
        #expect(removedSecond == .pending(second, number: 2))
        let staleSecond = ledger.finish(second, mark: Mark(sample: 20, photo: URL(filePath: "/tmp/two.png"), number: 2))
        #expect(!staleSecond)
        let fourth = UUID()
        ledger.enqueue(fourth)
        let fourthNumber = ledger.beginCapture(fourth)
        let finishedFourth = ledger.finish(
            fourth, mark: Mark(sample: 30, photo: URL(filePath: "/tmp/four.png"), number: 2))
        #expect(fourthNumber == 2)
        #expect(finishedFourth)
        #expect(ledger.marks.map(\.photo) == [URL(filePath: "/tmp/one.png"), URL(filePath: "/tmp/four.png")])
    }

    @Test func restoredMarksStayBeforeNewOnesAndTakingClearsThem() {
        let one = URL(filePath: "/tmp/one.png")
        let two = URL(filePath: "/tmp/two.png")
        var ledger = AnnotationLedger()
        let first = UUID()
        ledger.enqueue(first)
        _ = ledger.beginCapture(first)
        _ = ledger.finish(first, mark: Mark(sample: 10, photo: one, number: 1))
        let firstMarks = ledger.takeMarks(through: ledger.boundary())
        #expect(ledger.marks.isEmpty)
        let second = UUID()
        ledger.enqueue(second)
        _ = ledger.beginCapture(second)
        _ = ledger.finish(second, mark: Mark(sample: 20, photo: two, number: 2))
        ledger.restore(firstMarks)
        #expect(ledger.marks.map(\.photo) == [one, two])
        let taken = ledger.takeMarks(through: ledger.boundary())
        #expect(taken.count == 2)
        #expect(ledger.marks.isEmpty)
    }

    @Test func aMarkKeepsItsCaptureNumberAndNumbersRestartWhenNothingWaits() {
        let one = URL(filePath: "/tmp/one.png")
        let two = URL(filePath: "/tmp/two.png")
        let three = URL(filePath: "/tmp/three.png")
        var ledger = AnnotationLedger()
        let first = UUID()
        ledger.enqueue(first)
        let firstNumber = ledger.beginCapture(first)
        _ = ledger.finish(first, mark: Mark(sample: 10, photo: one, number: firstNumber ?? 0))
        let earlier = ledger.takeMarks(through: ledger.boundary())
        let second = UUID()
        ledger.enqueue(second)
        let secondNumber = ledger.beginCapture(second)
        _ = ledger.finish(second, mark: Mark(sample: 20, photo: two, number: secondNumber ?? 0))
        #expect(secondNumber == 2)
        ledger.restore(earlier)
        #expect(ledger.marks.map(\.number) == [1, 2])
        let third = UUID()
        ledger.enqueue(third)
        let thirdNumber = ledger.beginCapture(third)
        _ = ledger.finish(third, mark: Mark(sample: 30, photo: three, number: thirdNumber ?? 0))
        #expect(thirdNumber == 3)
        let all = ledger.takeMarks(through: ledger.boundary())
        ledger.settle(all)
        let fourth = UUID()
        ledger.enqueue(fourth)
        let fourthNumber = ledger.beginCapture(fourth)
        #expect(fourthNumber == 1)
    }

    @Test func aBoundaryLeavesNewerStrokesForTheNextTurn() {
        let one = URL(filePath: "/tmp/one.png")
        let two = URL(filePath: "/tmp/two.png")
        let three = URL(filePath: "/tmp/three.png")
        var ledger = AnnotationLedger()
        let first = UUID()
        let second = UUID()
        let third = UUID()
        ledger.enqueue(first)
        _ = ledger.beginCapture(first)
        _ = ledger.finish(first, mark: Mark(sample: 10, photo: one, number: 1))
        ledger.enqueue(second)
        let boundary = ledger.boundary()
        ledger.enqueue(third)
        let secondNumber = ledger.beginCapture(second)
        _ = ledger.finish(second, mark: Mark(sample: 20, photo: two, number: secondNumber ?? 0))
        let turn = ledger.takeMarks(through: boundary)
        #expect(turn.map(\.number) == [1, 2])
        #expect(ledger.marks.isEmpty)
        let thirdNumber = ledger.beginCapture(third)
        _ = ledger.finish(third, mark: Mark(sample: 30, photo: three, number: thirdNumber ?? 0))
        #expect(thirdNumber == 3)
        #expect(ledger.marks.map(\.number) == [3])
    }
}

struct CaptureWaitTests {
    @Test func aQuickCaptureFinishes() async {
        #expect(
            await CaptureWait.finishes(within: .milliseconds(300)) {
                try? await Task.sleep(for: .milliseconds(5))
            })
    }

    @Test func aStuckCaptureGivesUpAtTheLimit() async {
        #expect(
            await !CaptureWait.finishes(within: .milliseconds(20)) {
                try? await Task.sleep(for: .seconds(5))
            })
    }
}

struct AnnotationGeometryTests {
    @Test func keepsTheMinimumFrameAroundASmallStroke() throws {
        let crop = try #require(
            AnnotationGeometry.crop(
                for: [CGPoint(x: 500, y: 400), CGPoint(x: 510, y: 410)],
                in: CGRect(x: 0, y: 0, width: 1000, height: 800), scale: 1))
        #expect(crop.source == CGRect(x: 385, y: 325, width: 240, height: 160))
        #expect(crop.pixelSize == CGSize(width: 240, height: 160))
    }

    @Test(arguments: [
        (CGPoint(x: 2, y: 2), CGRect(x: 0, y: 0, width: 240, height: 160)),
        (CGPoint(x: 998, y: 2), CGRect(x: 760, y: 0, width: 240, height: 160)),
        (CGPoint(x: 2, y: 798), CGRect(x: 0, y: 640, width: 240, height: 160)),
        (CGPoint(x: 998, y: 798), CGRect(x: 760, y: 640, width: 240, height: 160)),
    ])
    func clampsTheCropToEveryDisplayEdge(_ point: CGPoint, _ source: CGRect) throws {
        let crop = try #require(
            AnnotationGeometry.crop(
                for: [point], in: CGRect(x: 0, y: 0, width: 1000, height: 800), scale: 1))
        #expect(crop.source == source)
    }

    @Test func limitsTheLongEdgeTo1024Pixels() throws {
        let display = CGRect(x: 0, y: 0, width: 3000, height: 2000)
        let crop = try #require(
            AnnotationGeometry.crop(
                for: [CGPoint(x: 10, y: 10), CGPoint(x: 2990, y: 1990)], in: display, scale: 2))
        #expect(crop.source == display)
        #expect(crop.pixelSize.width == 1024)
        #expect(crop.pixelSize.height == 683)
        #expect(AnnotationGeometry.crop(for: [], in: display, scale: 2) == nil)
        #expect(AnnotationGeometry.crop(for: [.zero], in: .zero, scale: 2) == nil)
    }

    @Test func addsPaddingAroundAWideStroke() throws {
        let display = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let crop = try #require(
            AnnotationGeometry.crop(
                for: [CGPoint(x: 100, y: 300), CGPoint(x: 700, y: 340)], in: display, scale: 2))
        #expect(crop.source == CGRect(x: 68, y: 240, width: 664, height: 160))
        #expect(crop.pixelSize == CGSize(width: 1024, height: 247))
    }
}

struct AnnotationPhotosTests {
    @Test func expiresOldPhotosButKeepsTheTake() throws {
        let folder = FileManager.default.temporaryDirectory.appending(
            path: "vocodr-annotation-photos-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        try AnnotationPhotos.prepare(folder)
        let now = Date(timeIntervalSince1970: 2_000_000)
        let old = folder.appending(path: "old.png")
        let fresh = folder.appending(path: "fresh.png")
        let kept = folder.appending(path: "kept.png")
        for url in [old, fresh, kept] { try AnnotationPhotos.write(Data("x".utf8), to: url) }
        try FileManager.default.setAttributes(
            [.modificationDate: now.addingTimeInterval(-25 * 3600)], ofItemAtPath: old.path)
        try FileManager.default.setAttributes(
            [.modificationDate: now.addingTimeInterval(-23 * 3600)], ofItemAtPath: fresh.path)
        try FileManager.default.setAttributes(
            [.modificationDate: now.addingTimeInterval(-48 * 3600)], ofItemAtPath: kept.path)
        #expect(AnnotationPhotos.expired(in: folder, now: now, keeping: [kept]).map(\.lastPathComponent) == ["old.png"])
        #expect(
            AnnotationPhotos.removeExpired(in: folder, now: now, keeping: [kept]).map(\.lastPathComponent) == [
                "old.png"
            ])
        #expect(!FileManager.default.fileExists(atPath: old.path))
        #expect(FileManager.default.fileExists(atPath: fresh.path))
        #expect(FileManager.default.fileExists(atPath: kept.path))
        let folderMode = try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int
        let fileMode = try FileManager.default.attributesOfItem(atPath: fresh.path)[.posixPermissions] as? Int
        #expect(folderMode == 0o700)
        #expect(fileMode == 0o600)
    }
}

struct AnnotationOfferTests {
    @Test func deleteIsOfferedOnlyWhileDrawingWithPhotos() {
        let listening = Pill.listening(.text)
        #expect(
            PillShortcuts(
                pill: listening, talk: .talk,
                annotation: AnnotationStatus(isDrawing: true, photoCount: 1)
            ).offersUndo)
        #expect(
            !PillShortcuts(
                pill: listening, talk: .talk,
                annotation: AnnotationStatus(isDrawing: false, photoCount: 1)
            ).offersUndo)
        #expect(
            !PillShortcuts(
                pill: listening, talk: .talk,
                annotation: AnnotationStatus(isDrawing: true, photoCount: 0)
            ).offersUndo)
        let call = PillShortcuts(
            pill: .call(.listening), talk: .talk,
            annotation: AnnotationStatus(isDrawing: true, photoCount: 2))
        #expect(call.offersUndo)
        #expect(call.offersMute)
        #expect(call.escapes == [[]])
        #expect(Pill.listening(.text).escapeModifiers(talk: .talk) == [[], .option])
        #expect(!PillShortcuts(pill: listening, talk: .talk).offersUndo)
    }

    @Test func theSquareShowsDrawingAndPhotosWithTheSameStrings() throws {
        let status = AnnotationStatus(isDrawing: true, photoCount: 2)
        let listening = try #require(SquareSign(.listening(.text), annotation: status, talkAndDraw: true))
        #expect(listening.title == "Listening")
        #expect(listening.detail?.contains(AnnotationText.draw) == true)
        #expect(listening.detail?.contains("2 photos") == true)
        #expect(listening.detail?.contains(AnnotationText.undo) == true)
        #expect((listening.detail?.count ?? 0) <= 54)
        let call = try #require(SquareSign(.call(.listening), annotation: status))
        #expect(call.title == "Call · listening")
        #expect(call.detail?.contains(AnnotationText.draw) == true)
        #expect(call.detail?.contains("2 photos") == true)
        #expect(call.detail?.contains(AnnotationText.undo) == true)
        let plain = try #require(SquareSign(.listening(.text), talkAndDraw: true))
        #expect(plain.detail == "tab dubs · esc cancels · ⌥⇧D draw")
        let lock = LockName(app: "Kagan", place: "Message", processID: 1)
        let locked = try #require(
            SquareSign(.call(.muted, lock: lock), annotation: status))
        #expect(locked.detail == "in Kagan · esc ends drawing · Draw · 2 photos · ⌫ undo")
        let held = try #require(SquareSign(.call(.capturing, lock: lock), annotation: status))
        #expect(held.detail == "in Kagan · esc sends · Draw · 2 photos · ⌫ undo")
        #expect(listening.detail?.hasPrefix("tab dubs · esc ends drawing") == true)
        #expect((locked.detail?.count ?? 0) <= 54)
        let scout = SpeakerIdentity(from: "Scout", color: HexColor(rgb: 0x112233))
        let speaking = Pill.call(.speaking, speaking: SpeakingState(speaker: scout))
        let named = try #require(SquareSign(speaking, annotation: status))
        #expect(named.title == "Scout")
        #expect(named.tint == .speaker(scout.resolvedColor!.liftedForDarkSurface))
        #expect(named.detail?.contains(AnnotationText.draw) == true)
        #expect(named.detail?.contains("2 photos") == true)
        #expect(named.detail?.contains(AnnotationText.undo) == true)
        let withoutPhotos = try #require(SquareSign(.listening(.text), annotation: AnnotationStatus(isDrawing: true)))
        #expect(withoutPhotos.detail?.contains(AnnotationText.draw) == true)
        #expect(withoutPhotos.detail?.contains("photo") != true)
    }
}

@MainActor
struct AnnotationPreferencesTests {
    @Test func talkAndDrawIsOffByDefaultAndPersists() throws {
        let suite = "AnnotationPreferencesTests-\(UUID().uuidString)"
        let store = try #require(UserDefaults(suiteName: suite))
        store.removePersistentDomain(forName: suite)
        defer { store.removePersistentDomain(forName: suite) }
        #expect(!Preferences(store: store).talkAndDraw)
        let preferences = Preferences(store: store)
        preferences.talkAndDraw = true
        #expect(Preferences(store: store).talkAndDraw)
    }
}

struct AnnotationRendererTests {
    @Test func paintsInkAndBadgeOnAMadeUpImage() throws {
        let width = 640
        let height = 400
        let base = try #require(makeScreen(width: width, height: height))
        let basePixels = Pixels(image: base)
        let crop = AnnotationCrop(
            source: CGRect(x: 0, y: 0, width: width, height: height),
            pixelSize: CGSize(width: width, height: height))
        let stroke = [
            CGPoint(x: 180, y: 140), CGPoint(x: 230, y: 118), CGPoint(x: 285, y: 142),
            CGPoint(x: 350, y: 200), CGPoint(x: 420, y: 250),
        ]
        let image = try #require(AnnotationRenderer.render(base: base, crop: crop, stroke: stroke, number: 1))
        #expect(image.width == width)
        #expect(image.height == height)
        let pixels = Pixels(image: image)
        #expect(pixels.count(near: (158, 66, 26), tolerance: 0.04) > 40)
        #expect(pixels.count(near: (239, 233, 222), tolerance: 0.04) > 40)
        #expect(pixels.count(near: (20, 26, 44), tolerance: 0.04) > 80)
        let corner = pixels.rgba(x: image.width - 3, y: 3)
        let original = basePixels.rgba(x: image.width - 3, y: 3)
        #expect(abs(corner.r - original.r) < 0.02)
        #expect(abs(corner.g - original.g) < 0.02)
        #expect(abs(corner.b - original.b) < 0.02)
        let data = try #require(AnnotationRenderer.pngData(for: image))
        #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let preview = FileManager.default.temporaryDirectory.appending(path: "vocodr-annotation-preview.png")
        defer { try? FileManager.default.removeItem(at: preview) }
        try data.write(to: preview)
        #expect(FileManager.default.fileExists(atPath: preview.path))
    }

    @Test func aSinglePointMakesAVisibleDot() throws {
        let base = try #require(makeScreen(width: 240, height: 160))
        let crop = AnnotationCrop(
            source: CGRect(x: 0, y: 0, width: 240, height: 160),
            pixelSize: CGSize(width: 240, height: 160))
        let image = try #require(
            AnnotationRenderer.render(base: base, crop: crop, stroke: [CGPoint(x: 120, y: 80)], number: 12))
        let pixels = Pixels(image: image)
        #expect(pixels.count(near: (158, 66, 26), tolerance: 0.04) > 2)
        #expect(pixels.count(near: (239, 233, 222), tolerance: 0.04) > 8)
        #expect(pixels.count(near: (20, 26, 44), tolerance: 0.04) > 80)
    }
}

private struct Pixels {
    let width: Int
    let height: Int
    let bytes: [UInt8]

    init(image: CGImage) {
        width = image.width
        height = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            bytes = []
            return
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let data = context.data else {
            bytes = []
            return
        }
        bytes = Array(
            UnsafeBufferPointer(
                start: data.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
    }

    func rgba(x: Int, y: Int) -> (r: Double, g: Double, b: Double, a: Double) {
        let offset = (y * width + x) * 4
        return (
            Double(bytes[offset]) / 255, Double(bytes[offset + 1]) / 255,
            Double(bytes[offset + 2]) / 255, Double(bytes[offset + 3]) / 255
        )
    }

    func count(near color: (Int, Int, Int), tolerance: Double) -> Int {
        var total = 0
        for offset in stride(from: 0, to: bytes.count, by: 4) {
            let r = Double(bytes[offset]) / 255
            let g = Double(bytes[offset + 1]) / 255
            let b = Double(bytes[offset + 2]) / 255
            if abs(r - Double(color.0) / 255) <= tolerance,
                abs(g - Double(color.1) / 255) <= tolerance,
                abs(b - Double(color.2) / 255) <= tolerance
            {
                total += 1
            }
        }
        return total
    }
}

private func makeScreen(width: Int, height: Int) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    context.setFillColor(CGColor(srgbRed: 0.86, green: 0.88, blue: 0.91, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(CGColor(srgbRed: 0.12, green: 0.16, blue: 0.28, alpha: 1))
    context.fill(CGRect(x: 40, y: 40, width: 180, height: 120))
    context.setFillColor(CGColor(srgbRed: 0.93, green: 0.51, blue: 0.24, alpha: 1))
    context.fill(CGRect(x: 300, y: 230, width: 260, height: 90))
    context.setStrokeColor(CGColor(srgbRed: 0.4, green: 0.45, blue: 0.55, alpha: 1))
    context.setLineWidth(2)
    for x in stride(from: 0, through: width, by: 80) {
        context.move(to: CGPoint(x: x, y: 0))
        context.addLine(to: CGPoint(x: x, y: height))
    }
    context.strokePath()
    return context.makeImage()
}

import CoreGraphics
import Foundation
import Testing
import VocodrCore

struct PillPositionTests {
    private static let laptopFrame = CGRect(x: 0, y: 40, width: 1440, height: 835)
    private static let pillSize = CGSize(width: 220, height: 44)
    private static let panelSize = CGSize(width: 560, height: 96)
    private static let bottomInset = 12.0

    @Test(arguments: [
        CGRect(x: 0, y: 0, width: 1440, height: 900),
        CGRect(x: 0, y: 70, width: 2560, height: 1345),
        CGRect(x: -1920, y: 20, width: 1920, height: 1035),
    ])
    func defaultOriginCentersAtBottomWithMargin(_ visibleFrame: CGRect) {
        let origin = PillPosition.resolvedOrigin(for: nil, in: visibleFrame, pillSize: Self.pillSize)
        #expect(Double(origin.x) == Double(visibleFrame.midX - Self.pillSize.width / 2))
        #expect(Double(origin.y) == Double(visibleFrame.minY) + PillPosition.defaultMargin)
    }

    @Test(arguments: [
        PillPosition(x: 0.0, y: 0.0),
        PillPosition(x: 1.0, y: 0.0),
        PillPosition(x: 0.0, y: 1.0),
        PillPosition(x: 1.0, y: 1.0),
        PillPosition(x: 0.25, y: 0.75),
        PillPosition(x: 0.8, y: 0.35),
    ])
    func customPositionRoundTrips(_ expected: PillPosition) throws {
        let origin = PillPosition.resolvedOrigin(for: expected, in: Self.laptopFrame, pillSize: Self.pillSize)
        let recovered = try #require(
            PillPosition.from(origin: origin, in: Self.laptopFrame, pillSize: Self.pillSize)
        )
        #expect(abs(recovered.x - expected.x) < 0.0001)
        #expect(abs(recovered.y - expected.y) < 0.0001)
        let resolvedAgain = PillPosition.resolvedOrigin(
            for: recovered, in: Self.laptopFrame, pillSize: Self.pillSize
        )
        #expect(abs(resolvedAgain.x - origin.x) < 0.001)
        #expect(abs(resolvedAgain.y - origin.y) < 0.001)
    }

    @Test(arguments: [
        (CGPoint(x: -400, y: 300), CGPoint(x: 24, y: 300)),
        (CGPoint(x: 2400, y: 300), CGPoint(x: 1196, y: 300)),
        (CGPoint(x: 400, y: -200), CGPoint(x: 400, y: 64)),
        (CGPoint(x: 400, y: 2000), CGPoint(x: 400, y: 807)),
    ])
    func clampsOriginsOnAllFourScreenEdges(_ raw: CGPoint, _ expected: CGPoint) {
        let clamped = PillPosition.clampedOrigin(raw, in: Self.laptopFrame, pillSize: Self.pillSize)
        #expect(clamped == expected)
    }

    @Test func clampsTheCapsuleItselfNearBothScreenEdges() {
        let capsule = CGSize(width: 180, height: 44)
        let left = PillPosition.clampedOrigin(CGPoint(x: -500, y: 300), in: Self.laptopFrame, pillSize: capsule)
        let right = PillPosition.clampedOrigin(CGPoint(x: 5000, y: 300), in: Self.laptopFrame, pillSize: capsule)
        #expect(Double(left.x) == Double(Self.laptopFrame.minX) + PillPosition.defaultMargin)
        #expect(Double(right.x) == Double(Self.laptopFrame.maxX - capsule.width) - PillPosition.defaultMargin)
        #expect(Double(right.x) > 1000)
    }

    @Test func clampsA180CapsuleInA560PanelToBothScreenEdges() {
        let capsule = CGSize(width: 180, height: 44)
        let offsetX = Double(Self.panelSize.width - capsule.width) / 2
        let left = PillPosition.clampedPanelOrigin(
            CGPoint(x: -1000, y: 300), in: Self.laptopFrame, panelSize: Self.panelSize, pillSize: capsule,
            bottomInset: Self.bottomInset)
        let right = PillPosition.clampedPanelOrigin(
            CGPoint(x: 5000, y: 300), in: Self.laptopFrame, panelSize: Self.panelSize, pillSize: capsule,
            bottomInset: Self.bottomInset)
        #expect(Double(left.x) == Double(Self.laptopFrame.minX) + PillPosition.defaultMargin - offsetX)
        #expect(
            Double(right.x) == Double(Self.laptopFrame.maxX - capsule.width) - PillPosition.defaultMargin - offsetX)
        #expect(Double(right.x) > 900)
    }

    @Test func resizingTheCapsuleKeepsItsCenterWithoutDrift() {
        let start = PillPosition.resolvedPanelOrigin(
            for: nil, in: Self.laptopFrame, panelSize: Self.panelSize, pillSize: .zero,
            bottomInset: Self.bottomInset)
        for size in [
            CGSize(width: 220, height: 44), CGSize(width: 380, height: 44), CGSize(width: 44, height: 44),
        ] {
            let origin = PillPosition.clampedPanelOrigin(
                start, in: Self.laptopFrame, panelSize: Self.panelSize, pillSize: size,
                bottomInset: Self.bottomInset)
            let pill = PillPosition.pillOrigin(
                forPanelOrigin: origin, panelSize: Self.panelSize, pillSize: size, bottomInset: Self.bottomInset)
            #expect(origin == start)
            #expect(abs(Double(pill.x + size.width / 2) - Double(Self.laptopFrame.midX)) < 0.001)
        }
    }

    @Test func resolvesSavedPanelPositionUsingTheCapsuleSize() throws {
        let saved = PillPosition(x: 0.25, y: 0.0)
        let panel = PillPosition.resolvedPanelOrigin(
            for: saved, in: Self.laptopFrame, panelSize: Self.panelSize, pillSize: Self.pillSize,
            bottomInset: Self.bottomInset)
        let pill = PillPosition.pillOrigin(
            forPanelOrigin: panel, panelSize: Self.panelSize, pillSize: Self.pillSize, bottomInset: Self.bottomInset)
        #expect(abs(Double(pill.x) - 317) < 0.001)
        #expect(abs(Double(pill.y) - 64) < 0.001)
        let recovered = try #require(
            PillPosition.from(
                panelOrigin: panel, in: Self.laptopFrame, panelSize: Self.panelSize, pillSize: Self.pillSize,
                bottomInset: Self.bottomInset))
        #expect(abs(recovered.x - saved.x) < 0.0001)
        #expect(abs(recovered.y - saved.y) < 0.0001)
    }

    @Test(arguments: [
        (0.0, 0.0, true),
        (10.0, 0.0, true),
        (-15.9, 0.0, true),
        (16.0, 0.0, true),
        (11.0, 11.0, true),
        (17.0, 0.0, false),
        (0.0, 17.0, false),
        (12.0, 12.0, false),
    ])
    func snapsToNilWithinMagneticThreshold(_ dx: Double, _ dy: Double, _ shouldSnap: Bool) {
        let center = PillPosition.defaultOrigin(in: Self.laptopFrame, pillSize: Self.pillSize)
        let dropped = CGPoint(x: center.x + dx, y: center.y + dy)
        let saved = PillPosition.from(origin: dropped, in: Self.laptopFrame, pillSize: Self.pillSize)
        if shouldSnap {
            #expect(saved == nil)
        } else {
            #expect(saved != nil)
        }
    }

    @Test func scalesProportionallyAcrossResolutions() throws {
        let studioFrame = CGRect(x: 0, y: 70, width: 2560, height: 1345)
        let smallFrame = CGRect(x: 0, y: 0, width: 1280, height: 720)
        let topRight = PillPosition(x: 1.0, y: 1.0)

        let studioOrigin = PillPosition.resolvedOrigin(for: topRight, in: studioFrame, pillSize: Self.pillSize)
        #expect(Double(studioOrigin.x) == Double(studioFrame.maxX - Self.pillSize.width) - PillPosition.defaultMargin)
        #expect(Double(studioOrigin.y) == Double(studioFrame.maxY - Self.pillSize.height) - PillPosition.defaultMargin)

        let smallOrigin = PillPosition.resolvedOrigin(for: topRight, in: smallFrame, pillSize: Self.pillSize)
        #expect(Double(smallOrigin.x) == Double(smallFrame.maxX - Self.pillSize.width) - PillPosition.defaultMargin)
        #expect(Double(smallOrigin.y) == Double(smallFrame.maxY - Self.pillSize.height) - PillPosition.defaultMargin)

        let narrowFrame = CGRect(x: 0, y: 0, width: 200, height: 400)
        let narrowOrigin = PillPosition.resolvedOrigin(for: topRight, in: narrowFrame, pillSize: Self.pillSize)
        #expect(narrowOrigin.x == narrowFrame.midX - Self.pillSize.width / 2)
        #expect(narrowOrigin.y >= narrowFrame.minY)
        #expect(narrowOrigin.y <= narrowFrame.maxY - Self.pillSize.height)
    }

    @Test(arguments: [
        (CGRect(x: 0, y: 0, width: 500, height: 400), 332.0),
        (CGRect(x: 0, y: 0, width: 1440, height: 120), 52.0),
        (CGRect(x: 0, y: 0, width: 1440, height: 80), 24.0),
        (CGRect.zero, 0.0),
    ])
    func handlesDegenerateFramesForResolutionAndFromOrigin(_ frame: CGRect, _ expectedY: Double) {
        let resolved = PillPosition.resolvedOrigin(
            for: PillPosition(x: 1.0, y: 1.0), in: frame, pillSize: Self.pillSize
        )
        #expect(resolved.x.isFinite)
        #expect(resolved.y.isFinite)
        #expect(resolved.y >= frame.minY)
        #expect(resolved.y <= max(frame.minY, frame.maxY - Self.pillSize.height))
        #expect(Double(resolved.y) == expectedY)

        let saved = PillPosition.from(
            origin: CGPoint(x: 9999, y: 9999), in: frame, pillSize: Self.pillSize
        )
        if let saved {
            #expect(saved.x >= 0 && saved.x <= 1)
            #expect(saved.y >= 0 && saved.y <= 1)
            #expect(saved.x.isFinite && saved.y.isFinite)
        }
    }

    @Test func clampsNegativeMarginInDefaultOrigin() {
        let origin = PillPosition.defaultOrigin(in: Self.laptopFrame, pillSize: Self.pillSize, margin: -20)
        #expect(Double(origin.y) == Double(Self.laptopFrame.minY))
    }

    @Test func clampsOutOfRangeAndNonFiniteCoordinates() throws {
        let json = Data(#"{"x": 2.5, "y": -0.4}"#.utf8)
        let decoded = try JSONDecoder().decode(PillPosition.self, from: json)
        #expect(decoded.x == 1.0)
        #expect(decoded.y == 0.0)
        let origin = PillPosition.resolvedOrigin(for: decoded, in: Self.laptopFrame, pillSize: Self.pillSize)
        #expect(Double(origin.x) == Double(Self.laptopFrame.maxX - Self.pillSize.width) - PillPosition.defaultMargin)
        #expect(Double(origin.y) == Double(Self.laptopFrame.minY) + PillPosition.defaultMargin)

        let nonFinite = PillPosition(x: .nan, y: .infinity)
        #expect(nonFinite.x == 0.5)
        #expect(nonFinite.y == 0.5)
    }

    @Test func encodesAndDecodesCleanly() throws {
        let original = PillPosition(x: 0.3, y: 0.65)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(PillPosition.self, from: data)
        #expect(decoded == original)
    }

    @Test func aWidenedPillAtASharedEdgeStaysOnTheScreenThatHoldsItsCenter() {
        let primary = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let pill = CGRect(x: -264, y: 24, width: 300, height: 44)
        #expect(PillPosition.screenIndex(holding: pill, among: [primary, left]) == 1)
        #expect(PillPosition.screenIndex(holding: pill.offsetBy(dx: 5000, dy: 0), among: [primary, left]) == nil)
    }
}

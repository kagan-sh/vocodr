import CoreGraphics
import Foundation
import Testing
import VocodrCore

struct PillPositionTests {
    private static let laptopFrame = CGRect(x: 0, y: 40, width: 1440, height: 835)
    private static let panelSize = CGSize(width: 560, height: 96)

    @Test(arguments: [
        CGRect(x: 0, y: 0, width: 1440, height: 900),
        CGRect(x: 0, y: 70, width: 2560, height: 1345),
        CGRect(x: -1920, y: 20, width: 1920, height: 1035),
    ])
    func defaultOriginCentersAtBottomWithMargin(_ visibleFrame: CGRect) {
        let origin = PillPosition.resolvedOrigin(for: nil, in: visibleFrame, panelSize: Self.panelSize)
        #expect(Double(origin.x) == Double(visibleFrame.midX - Self.panelSize.width / 2))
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
        let origin = PillPosition.resolvedOrigin(for: expected, in: Self.laptopFrame, panelSize: Self.panelSize)
        let recovered = try #require(
            PillPosition.from(origin: origin, in: Self.laptopFrame, panelSize: Self.panelSize)
        )
        #expect(abs(recovered.x - expected.x) < 0.0001)
        #expect(abs(recovered.y - expected.y) < 0.0001)
        let resolvedAgain = PillPosition.resolvedOrigin(
            for: recovered, in: Self.laptopFrame, panelSize: Self.panelSize
        )
        #expect(abs(resolvedAgain.x - origin.x) < 0.001)
        #expect(abs(resolvedAgain.y - origin.y) < 0.001)
    }

    @Test(arguments: [
        (CGPoint(x: -400, y: 300), CGPoint(x: 24, y: 300)),
        (CGPoint(x: 2400, y: 300), CGPoint(x: 856, y: 300)),
        (CGPoint(x: 400, y: -200), CGPoint(x: 400, y: 64)),
        (CGPoint(x: 400, y: 2000), CGPoint(x: 400, y: 755)),
    ])
    func clampsOriginsOnAllFourScreenEdges(_ raw: CGPoint, _ expected: CGPoint) {
        let clamped = PillPosition.clampedOrigin(raw, in: Self.laptopFrame, panelSize: Self.panelSize)
        #expect(clamped == expected)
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
        let center = PillPosition.defaultOrigin(in: Self.laptopFrame, panelSize: Self.panelSize)
        let dropped = CGPoint(x: center.x + dx, y: center.y + dy)
        let saved = PillPosition.from(origin: dropped, in: Self.laptopFrame, panelSize: Self.panelSize)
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

        let studioOrigin = PillPosition.resolvedOrigin(for: topRight, in: studioFrame, panelSize: Self.panelSize)
        #expect(Double(studioOrigin.x) == Double(studioFrame.maxX - Self.panelSize.width) - PillPosition.defaultMargin)
        #expect(Double(studioOrigin.y) == Double(studioFrame.maxY - Self.panelSize.height) - PillPosition.defaultMargin)

        let smallOrigin = PillPosition.resolvedOrigin(for: topRight, in: smallFrame, panelSize: Self.panelSize)
        #expect(Double(smallOrigin.x) == Double(smallFrame.maxX - Self.panelSize.width) - PillPosition.defaultMargin)
        #expect(Double(smallOrigin.y) == Double(smallFrame.maxY - Self.panelSize.height) - PillPosition.defaultMargin)

        let narrowFrame = CGRect(x: 0, y: 0, width: 500, height: 400)
        let narrowOrigin = PillPosition.resolvedOrigin(for: topRight, in: narrowFrame, panelSize: Self.panelSize)
        #expect(narrowOrigin.x == narrowFrame.midX - Self.panelSize.width / 2)
        #expect(narrowOrigin.y >= narrowFrame.minY)
        #expect(narrowOrigin.y <= narrowFrame.maxY - Self.panelSize.height)
    }

    @Test(arguments: [
        (CGRect(x: 0, y: 0, width: 500, height: 400), 280.0),
        (CGRect(x: 0, y: 0, width: 1440, height: 120), 24.0),
        (CGRect(x: 0, y: 0, width: 1440, height: 80), 0.0),
        (CGRect.zero, 0.0),
    ])
    func handlesDegenerateFramesForResolutionAndFromOrigin(_ frame: CGRect, _ expectedY: Double) {
        let resolved = PillPosition.resolvedOrigin(
            for: PillPosition(x: 1.0, y: 1.0), in: frame, panelSize: Self.panelSize
        )
        #expect(resolved.x.isFinite)
        #expect(resolved.y.isFinite)
        #expect(resolved.y >= frame.minY)
        #expect(resolved.y <= max(frame.minY, frame.maxY - Self.panelSize.height))
        #expect(Double(resolved.y) == expectedY)

        let saved = PillPosition.from(
            origin: CGPoint(x: 9999, y: 9999), in: frame, panelSize: Self.panelSize
        )
        if let saved {
            #expect(saved.x >= 0 && saved.x <= 1)
            #expect(saved.y >= 0 && saved.y <= 1)
            #expect(saved.x.isFinite && saved.y.isFinite)
        }
    }

    @Test func clampsNegativeMarginInDefaultOrigin() {
        let origin = PillPosition.defaultOrigin(in: Self.laptopFrame, panelSize: Self.panelSize, margin: -20)
        #expect(Double(origin.y) == Double(Self.laptopFrame.minY))
    }

    @Test func clampsOutOfRangeAndNonFiniteCoordinates() throws {
        let json = Data(#"{"x": 2.5, "y": -0.4}"#.utf8)
        let decoded = try JSONDecoder().decode(PillPosition.self, from: json)
        #expect(decoded.x == 1.0)
        #expect(decoded.y == 0.0)
        let origin = PillPosition.resolvedOrigin(for: decoded, in: Self.laptopFrame, panelSize: Self.panelSize)
        #expect(Double(origin.x) == Double(Self.laptopFrame.maxX - Self.panelSize.width) - PillPosition.defaultMargin)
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
}

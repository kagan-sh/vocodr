import CoreGraphics
import VocodrCore
import Testing

struct KnobDialTests {
    private let center = CGPoint(x: 50, y: 50)

    private func drag(_ dial: KnobDial, from index: Int, start: CGPoint, to location: CGPoint) -> Int {
        dial.dragged(KnobDrag(index: index, start: start, location: location, center: center, capRadius: 20))
    }

    @Test func spreadsTicksOverTheSweep() {
        #expect(KnobDial(count: 3).tickAngles == [-135, 0, 135])
        #expect(KnobDial(count: 11).tickAngles[7] == 54)
        #expect(KnobDial(count: 1).tickAngles == [0])
        #expect(KnobDial(count: 0).tickAngles.isEmpty)
    }

    @Test func stepsStayWithinTheChoices() {
        let dial = KnobDial(count: 5)
        #expect(dial.stepped(4, by: 1) == 4)
        #expect(dial.stepped(0, by: -1) == 0)
        #expect(dial.stepped(2, by: 1) == 3)
        #expect(KnobDial(count: 0).stepped(0, by: 1) == 0)
    }

    @Test func aClickGoesRoundToTheFirst() {
        let dial = KnobDial(count: 3)
        #expect(dial.clicked(1) == 2)
        #expect(dial.clicked(2) == 0)
        #expect(KnobDial(count: 1).clicked(0) == 0)
        #expect(KnobDial(count: 0).clicked(0) == 0)
    }

    @Test func snapsAnAngleToTheNearestDetent() {
        let dial = KnobDial(count: 5)
        #expect(dial.nearest(toAngle: -135) == 0)
        #expect(dial.nearest(toAngle: 10) == 2)
        #expect(dial.nearest(toAngle: 40) == 3)
        #expect(dial.nearest(toAngle: 170) == 4)
        #expect(dial.nearest(toAngle: -170) == 0)
    }

    @Test func measuresAnglesClockwiseFromUp() {
        #expect(KnobDial.angle(of: CGPoint(x: 50, y: 10), around: center) == 0)
        #expect(KnobDial.angle(of: CGPoint(x: 90, y: 50), around: center) == 90)
        #expect(KnobDial.angle(of: CGPoint(x: 10, y: 50), around: center) == -90)
    }

    @Test func aDragUpOnTheCapTurnsRight() {
        let dial = KnobDial(count: 5)
        #expect(drag(dial, from: 1, start: center, to: CGPoint(x: 50, y: 2)) == 3)
        #expect(drag(dial, from: 1, start: center, to: CGPoint(x: 50, y: 70)) == 0)
        #expect(drag(dial, from: 1, start: center, to: CGPoint(x: 50, y: 40)) == 1)
    }

    @Test func aDragFromTheRingPointsTheKnob() {
        let dial = KnobDial(count: 5)
        #expect(drag(dial, from: 0, start: CGPoint(x: 50, y: 15), to: CGPoint(x: 90, y: 50)) == 3)
    }

    @Test func aShortDragIsAClick() {
        #expect(drag(KnobDial(count: 3), from: 2, start: center, to: CGPoint(x: 51, y: 51)) == 0)
    }

    @Test func aWheelClickIsOneDetentAndTrackpadDeltasAddUp() {
        var scroll = KnobScroll()
        #expect(scroll.steps(for: 0.3, precise: false) == 1)
        #expect(scroll.steps(for: -4, precise: false) == -1)
        #expect(scroll.steps(for: 10, precise: true) == 0)
        #expect(scroll.steps(for: 10, precise: true) == 1)
        #expect(scroll.steps(for: -20, precise: true) == -1)
    }

    @Test func theMenuBarKnobLightsItsTicksBackAndForth() {
        #expect((0..<14).map { KnobSweep.frame(at: $0, count: 4) } == [0, 1, 2, 3, 2, 1, 0, 1, 2, 3, 2, 1, 0, 1])
        #expect(KnobSweep.frame(at: 5, count: 1) == 0)
        #expect((0..<8).map { KnobSweep.angles[KnobSweep.frame(at: $0)] } == [-135, -90, -45, 0, 45, 90, 135, 90])
    }
}

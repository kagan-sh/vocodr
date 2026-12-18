import CappuccinoCore
import Testing

struct HotkeyGestureTests {
    let t0 = Duration.seconds(7200)

    @Test func holdStopsOnRelease() {
        var gesture = HotkeyGesture()
        #expect(gesture.press(at: t0) == .start)
        #expect(gesture.release(at: t0 + .milliseconds(800)) == .stop)
    }

    @Test func releaseAtTheThresholdCountsAsHold() {
        var gesture = HotkeyGesture()
        _ = gesture.press(at: t0)
        #expect(gesture.release(at: t0 + HotkeyGesture.holdThreshold) == .stop)
    }

    @Test func tapLatchesUntilTheNextPress() {
        var gesture = HotkeyGesture()
        #expect(gesture.press(at: t0) == .start)
        #expect(gesture.release(at: t0 + .milliseconds(100)) == nil)
        #expect(gesture.press(at: t0 + .seconds(5)) == .stop)
        #expect(gesture.release(at: t0 + .milliseconds(5100)) == nil)
    }

    @Test func repeatedPressWhileHoldingIsIgnored() {
        var gesture = HotkeyGesture()
        _ = gesture.press(at: t0)
        #expect(gesture.press(at: t0 + .milliseconds(50)) == nil)
        #expect(gesture.release(at: t0 + .seconds(1)) == .stop)
    }

    @Test func strayReleaseIsIgnored() {
        var gesture = HotkeyGesture()
        #expect(gesture.release(at: t0) == nil)
        #expect(gesture.press(at: t0 + .seconds(1)) == .start)
    }

    @Test func resetForgetsALatch() {
        var gesture = HotkeyGesture()
        _ = gesture.press(at: t0)
        _ = gesture.release(at: t0 + .milliseconds(100))
        gesture.reset()
        #expect(gesture.press(at: t0 + .seconds(1)) == .start)
    }

    @Test func startsAgainAfterAFullCycle() {
        var gesture = HotkeyGesture()
        _ = gesture.press(at: t0)
        _ = gesture.release(at: t0 + .seconds(1))
        #expect(gesture.press(at: t0 + .seconds(2)) == .start)
    }

    @Test func toggleStartsLatchedSoTheNextPressStops() {
        var gesture = HotkeyGesture()
        #expect(gesture.toggle() == .start)
        #expect(gesture.press(at: t0) == .stop)
        #expect(gesture.release(at: t0 + .milliseconds(50)) == nil)
    }

    @Test func toggleStopsAHold() {
        var gesture = HotkeyGesture()
        _ = gesture.press(at: t0)
        #expect(gesture.toggle() == .stop)
        #expect(gesture.press(at: t0 + .seconds(1)) == .start)
    }

    @Test func aTapHandledLateIsStillATap() {
        var gesture = HotkeyGesture()
        let pressed = t0
        let released = t0 + .milliseconds(120)
        // The release is handled seconds later, after a slow start; only the event times count.
        #expect(gesture.press(at: pressed) == .start)
        #expect(gesture.release(at: released) == nil)
        #expect(gesture.press(at: t0 + .seconds(4)) == .stop)
    }
}

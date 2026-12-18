import CappuccinoCore
import Testing

struct RestartGuardTests {
    let t0 = ContinuousClock.now

    @Test func givesUpOnAnEngineThatNeverGetsReady() {
        var restarts = RestartGuard()
        let stops = [0, 4, 8].map { restarts.stopped(at: t0 + .seconds($0)) }
        #expect(stops == [true, true, false])
    }

    @Test func countsStopsSoonAfterReady() {
        var restarts = RestartGuard()
        for attempt in 1...RestartGuard.attempts {
            let start = t0 + .seconds(10 * attempt)
            restarts.ready(at: start)
            let again = restarts.stopped(at: start + .seconds(5))
            #expect(again == (attempt < RestartGuard.attempts))
        }
    }

    @Test func aLongRunStartsAFreshCount() {
        var restarts = RestartGuard()
        _ = restarts.stopped(at: t0)
        restarts.ready(at: t0 + .seconds(4))
        _ = restarts.stopped(at: t0 + .seconds(6))
        restarts.ready(at: t0 + .seconds(10))
        let afterALongRun = restarts.stopped(at: t0 + .seconds(10) + RestartGuard.steady)
        restarts.ready(at: t0 + .seconds(200))
        let soonAfter = restarts.stopped(at: t0 + .seconds(201))
        #expect(afterALongRun)
        #expect(soonAfter)
    }
}

import XCTest
@testable import GymTracker

@MainActor
final class ActivityContentTests: XCTestCase {
    private var date = Date(timeIntervalSinceReferenceDate: 1_000)
    private var timer: WorkoutTimer!
    // countdown 3 → warmup 10 → exercise 5 → rest 3 → exercise 5 → rest 3
    private let config = WorkoutConfig(countdown: 3, warmup: 10, exercise: 5, rest: 3,
                                       sets: 2, cycles: 1, recovery: 0, cooldown: 0)

    override func setUp() async throws {
        timer = WorkoutTimer { [unowned self] in self.date }
        timer.load(config)
    }

    private func advance(_ s: TimeInterval) { date += s; timer.tick() }

    func testRunningPhaseEndsWhenTheTimerSaysAndGoesStaleShortlyAfter() throws {
        timer.start()
        advance(5) // 2 s into warmup, 8 left
        let state = try XCTUnwrap(ActivityContentBuilder.state(of: timer, config: config, now: date))
        XCTAssertEqual(state.phase, .warmup)
        XCTAssertEqual(state.phaseEnd.timeIntervalSince(date), 8, accuracy: 0.001)
        XCTAssertEqual(state.phaseEnd.timeIntervalSince(state.phaseStart), 10, accuracy: 0.001)
        let stale = try XCTUnwrap(ActivityContentBuilder.staleDate(for: state),
                                  "without a stale date a missed update freezes the lock screen at 0:00")
        XCTAssertEqual(stale.timeIntervalSince(state.phaseEnd), ActivityContentBuilder.staleGrace, accuracy: 0.001)
    }

    func testPausedPhaseKeepsItsTimeLeftAndNeverGoesStale() throws {
        timer.start()
        advance(5)
        timer.pause()
        date += 120 // paused for two minutes
        let state = try XCTUnwrap(ActivityContentBuilder.state(of: timer, config: config, now: date))
        XCTAssertTrue(state.isPaused)
        XCTAssertEqual(state.pausedRemaining, 8, accuracy: 0.001)
        XCTAssertNil(ActivityContentBuilder.staleDate(for: state))
    }

    func testAfterWarmupTheContentIsTheFirstSetNotWarmupAtZero() throws {
        timer.start()
        advance(3)
        advance(10.2) // warmup is over
        let state = try XCTUnwrap(ActivityContentBuilder.state(of: timer, config: config, now: date))
        XCTAssertEqual(state.phase, .exercise)
        XCTAssertEqual(state.set, 1)
        XCTAssertGreaterThan(state.phaseEnd, date)
    }
}

import XCTest
@testable import GymTracker

@MainActor
final class WorkoutTimerTests: XCTestCase {
    private var date = Date(timeIntervalSinceReferenceDate: 0)
    private var events: [WorkoutTimer.Event] = []
    private var timer: WorkoutTimer!

    override func setUp() async throws {
        date = Date(timeIntervalSinceReferenceDate: 0)
        events = []
        timer = WorkoutTimer { [unowned self] in self.date }
        timer.onEvent = { [unowned self] in self.events.append($0) }
        // countdown 3 → exercise 5 → rest 3 → exercise 5 → rest 3 = 19 s
        timer.load(WorkoutConfig(countdown: 3, warmup: 0, exercise: 5, rest: 3,
                                 sets: 2, cycles: 1, recovery: 0, cooldown: 0))
    }

    private func advance(_ seconds: TimeInterval) {
        date += seconds
        timer.tick()
    }

    func testStartAnnouncesFirstPhase() {
        timer.start()
        XCTAssertEqual(timer.state, .running)
        XCTAssertEqual(events, [.phaseStarted(.countdown)])
    }

    func testPhaseChangesAndTicks() {
        timer.start()
        advance(1)    // 2 left in countdown
        advance(1)    // 1 left
        advance(1.1)  // into exercise
        XCTAssertEqual(timer.phase, .exercise)
        XCTAssertEqual(timer.current?.set, 1)
        XCTAssertEqual(events, [.phaseStarted(.countdown), .tick(2), .tick(1), .phaseStarted(.exercise)])
    }

    func testPauseFreezesTime() {
        timer.start()
        advance(4)
        timer.pause()
        date += 100
        timer.tick()
        XCTAssertEqual(timer.elapsed, 4, accuracy: 0.001)
        timer.start()
        advance(1)
        XCTAssertEqual(timer.elapsed, 5, accuracy: 0.001)
        XCTAssertEqual(timer.state, .running)
    }

    func testFinishAndStop() {
        timer.start()
        advance(30)
        XCTAssertEqual(timer.state, .finished)
        XCTAssertEqual(timer.phase, .done)
        XCTAssertEqual(events.last, .finished)

        timer.stop()
        XCTAssertEqual(timer.state, .idle)
        XCTAssertEqual(timer.elapsed, 0)
    }

    func testRestartAfterFinish() {
        timer.start()
        advance(30)
        events = []
        timer.start()
        XCTAssertEqual(timer.state, .running)
        XCTAssertEqual(timer.elapsed, 0)
        XCTAssertEqual(events, [.phaseStarted(.countdown)])
    }

    // MARK: Skip and back
    // Timeline: countdown 0–3, exercise 3–8, rest 8–11, exercise 11–16, rest 16–19.

    func testSkipJumpsToNextPhase() {
        timer.start()
        advance(1)
        timer.skip()
        XCTAssertEqual(timer.phase, .exercise)
        XCTAssertEqual(timer.elapsed, 3, accuracy: 0.001)
        XCTAssertEqual(events.last, .phaseStarted(.exercise))
        advance(1)
        XCTAssertEqual(timer.elapsed, 4, accuracy: 0.001)
    }

    func testSkipOnLastPhaseFinishes() {
        timer.start()
        advance(17)
        timer.skip()
        XCTAssertEqual(timer.state, .finished)
        XCTAssertEqual(events.last, .finished)
    }

    func testBackRestartsPhaseAfterTwoSeconds() {
        timer.start()
        advance(6) // 3 s into the first exercise
        timer.back()
        XCTAssertEqual(timer.phase, .exercise)
        XCTAssertEqual(timer.elapsed, 3, accuracy: 0.001)
        XCTAssertEqual(events.last, .phaseStarted(.exercise))
    }

    func testBackGoesToPreviousPhaseEarly() {
        timer.start()
        advance(9) // 1 s into the first rest
        timer.back()
        XCTAssertEqual(timer.phase, .exercise)
        XCTAssertEqual(timer.elapsed, 3, accuracy: 0.001)
    }

    func testSkipWhilePausedStaysPaused() {
        timer.start()
        advance(1)
        timer.pause()
        timer.skip()
        date += 50
        timer.tick()
        XCTAssertEqual(timer.state, .paused)
        XCTAssertEqual(timer.elapsed, 3, accuracy: 0.001)
        timer.start()
        advance(2)
        XCTAssertEqual(timer.elapsed, 5, accuracy: 0.001)
    }

    func testSkipAndBackIgnoredWhenIdle() {
        timer.skip()
        timer.back()
        XCTAssertEqual(timer.state, .idle)
        XCTAssertTrue(events.isEmpty)
    }
}

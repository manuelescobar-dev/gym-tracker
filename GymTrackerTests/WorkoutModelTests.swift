import XCTest
@testable import GymTracker

@MainActor
private final class FakeLiveActivity: LiveActivityUpdating {
    var updates: [WorkoutActivityAttributes.ContentState] = []
    var finished = false
    var ended = false
    func update(_ state: WorkoutActivityAttributes.ContentState, routineName: String) { updates.append(state) }
    func finish(_ state: WorkoutActivityAttributes.ContentState) { finished = true }
    func end() { ended = true }
}

@MainActor
private final class FakeRuntime: WorkoutRuntime {
    var running = false
    var starts = 0
    func start() async { running = true; starts += 1 }
    func end() { running = false }
}

@MainActor
final class WorkoutModelTests: XCTestCase {
    private var date = Date(timeIntervalSinceReferenceDate: 0)
    private var liveActivity: FakeLiveActivity!
    private var runtime: FakeRuntime!
    private var model: WorkoutModel!

    override func setUp() async throws {
        date = Date(timeIntervalSinceReferenceDate: 0)
        liveActivity = FakeLiveActivity()
        runtime = FakeRuntime()
        let defaults = UserDefaults(suiteName: "WorkoutModelTests-\(UUID())")!
        WorkoutConfig(countdown: 3, warmup: 10, exercise: 5, rest: 3,
                      sets: 2, cycles: 1, recovery: 0, cooldown: 0).save(to: defaults)
        model = WorkoutModel(
            store: RoutineStore(defaults: defaults),
            timer: WorkoutTimer { [unowned self] in self.date },
            usage: UsageStats(defaults: defaults),
            liveActivity: liveActivity,
            runtime: runtime
        )
    }

    override func tearDown() async throws {
        model.stop()
    }

    /// Lets the runtime's start task run.
    private func settle() async { await Task.yield(); await Task.yield() }

    // Regression: with only background audio running, iOS refused every Live Activity
    // update once the phone locked, so the lock screen froze on "Warmup 0:00".
    func testStartingARoutineStartsTheWorkoutRuntimeAndStoppingEndsIt() async {
        model.toggle()
        await settle()
        XCTAssertTrue(runtime.running, "without the workout runtime, iOS refuses lock screen updates in background")

        model.toggle() // pause
        model.toggle() // resume
        await settle()
        XCTAssertEqual(runtime.starts, 1, "pausing and resuming keeps the same session")

        model.stop()
        XCTAssertFalse(runtime.running)
        XCTAssertTrue(liveActivity.ended)
    }

    func testFinishingEndsTheWorkoutRuntimeAndShowsDone() async {
        model.toggle()
        await settle()
        date += 100
        model.timer.tick()
        XCTAssertFalse(runtime.running)
        XCTAssertTrue(liveActivity.finished)
    }

    func testPhaseChangeUpdatesTheLockScreen() {
        model.toggle()
        date += 3.1
        model.timer.tick()
        XCTAssertEqual(liveActivity.updates.last?.phase, .warmup)
    }

    func testAudioInterruptionPausesAndTheLockScreenShowsPaused() throws {
        model.toggle()
        date += 5 // 2 s into warmup
        model.timer.tick()
        model.audioInterrupted()
        let last = try XCTUnwrap(liveActivity.updates.last)
        XCTAssertTrue(last.isPaused)
        XCTAssertEqual(last.phase, .warmup)
        XCTAssertEqual(last.pausedRemaining, 8, accuracy: 0.001)
    }

    func testComingBackToTheAppCatchesTheLockScreenUp() throws {
        model.toggle()
        date += 14 // warmup ended while nothing ticked
        model.catchUp()
        let last = try XCTUnwrap(liveActivity.updates.last)
        XCTAssertEqual(last.phase, .exercise)
        XCTAssertEqual(last.set, 1)
    }
}

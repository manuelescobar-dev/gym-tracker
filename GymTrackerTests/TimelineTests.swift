import XCTest
@testable import GymTracker

final class TimelineTests: XCTestCase {
    func testScreenshotConfigTotalsEightMinutesTenSeconds() {
        let config = WorkoutConfig(countdown: 3, warmup: 30, exercise: 45, rest: 1,
                                   sets: 10, cycles: 1, recovery: 0, cooldown: 0)
        XCTAssertEqual(Timeline.exerciseTime(config), 8 * 60 + 10)
        XCTAssertEqual(Format.short(Timeline.exerciseTime(config)), "8 min, 10 sec")
    }

    func testOrderAndZeroLengthPhasesSkipped() {
        let config = WorkoutConfig(countdown: 0, warmup: 0, exercise: 10, rest: 5,
                                   sets: 2, cycles: 1, recovery: 0, cooldown: 0)
        let phases = Timeline.build(config).map(\.phase)
        XCTAssertEqual(phases, [.exercise, .rest, .exercise, .rest])
    }

    func testRecoveryBetweenCyclesReplacesLastRest() {
        let config = WorkoutConfig(countdown: 3, warmup: 0, exercise: 10, rest: 5,
                                   sets: 2, cycles: 2, recovery: 30, cooldown: 20)
        let phases = Timeline.build(config).map(\.phase)
        XCTAssertEqual(phases, [
            .countdown,
            .exercise, .rest, .exercise, .recovery,
            .exercise, .rest, .exercise, .cooldown,
        ])
    }

    func testSegmentsAreContiguousWithSetAndCycleNumbers() {
        let config = WorkoutConfig(countdown: 3, warmup: 5, exercise: 10, rest: 5,
                                   sets: 2, cycles: 2, recovery: 7, cooldown: 0)
        let segments = Timeline.build(config)
        for (a, b) in zip(segments, segments.dropFirst()) {
            XCTAssertEqual(a.end, b.start)
        }
        let work = segments.filter { $0.phase == .exercise }
        XCTAssertEqual(work.map(\.set), [1, 2, 1, 2])
        XCTAssertEqual(work.map(\.cycle), [1, 1, 2, 2])
    }

    func testFormats() {
        XCTAssertEqual(Format.short(45), "45 sec")
        XCTAssertEqual(Format.short(120), "2 min")
        XCTAssertEqual(Format.clock(490), "8:10")
        XCTAssertEqual(Format.clock(5), "0:05")
    }
}

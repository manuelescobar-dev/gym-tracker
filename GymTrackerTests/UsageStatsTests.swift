import XCTest
@testable import GymTracker

final class UsageStatsTests: XCTestCase {
    private var stats: UsageStats!

    override func setUp() {
        stats = UsageStats(defaults: UserDefaults(suiteName: "UsageStatsTests-\(UUID())")!)
    }

    func testDefaultsWhenUnused() {
        XCTAssertEqual(stats.quickPicks(for: .rest), [10, 15, 30, 45, 60])
    }

    func testMostUsedFirstThenDefaults() {
        stats.record(90, for: .rest)
        stats.record(90, for: .rest)
        stats.record(30, for: .rest)
        XCTAssertEqual(stats.quickPicks(for: .rest), [90, 30, 10, 15, 45])
    }

    func testFieldsAreIndependent() {
        stats.record(75, for: .exercise)
        XCTAssertEqual(stats.quickPicks(for: .rest).first, 10)
        XCTAssertEqual(stats.quickPicks(for: .exercise).first, 75)
    }
}

import XCTest
@testable import GymTracker

@MainActor
final class RoutineStoreTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "RoutineStoreTests-\(UUID())")
    }

    func testMigratesV1ConfigIntoFirstRoutine() {
        var v1 = WorkoutConfig()
        v1.exercise = 50
        v1.save(to: defaults)
        let store = RoutineStore(defaults: defaults)
        XCTAssertEqual(store.routines.count, 1)
        XCTAssertEqual(store.selected.config.exercise, 50)
        XCTAssertEqual(store.selected.name, "")
    }

    func testEditsSaveIntoSelectedRoutineAndPersist() {
        let store = RoutineStore(defaults: defaults)
        store.selected.config.rest = 42
        store.selected.name = "Legs"
        let reloaded = RoutineStore(defaults: defaults)
        XCTAssertEqual(reloaded.selected.config.rest, 42)
        XCTAssertEqual(reloaded.selected.displayName, "Legs")
    }

    func testDuplicateSelectsCopyAndDeleteKeepsOne() {
        let store = RoutineStore(defaults: defaults)
        let first = store.selectedID
        let copy = store.duplicateSelected()
        XCTAssertEqual(store.routines.count, 2)
        XCTAssertEqual(store.selectedID, copy.id)

        store.delete(copy.id)
        XCTAssertEqual(store.routines.count, 1)
        XCTAssertEqual(store.selectedID, first)

        store.delete(first)
        XCTAssertEqual(store.routines.count, 1, "the last routine can't be deleted")
    }

    func testDisplayNameFallsBackToSummary() {
        let routine = Routine(name: "  ", config: WorkoutConfig(exercise: 45, rest: 15, sets: 10, cycles: 2))
        XCTAssertEqual(routine.displayName, "45s · 15s × 10 × 2")
    }
}

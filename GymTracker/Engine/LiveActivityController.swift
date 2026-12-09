import ActivityKit
import Foundation

/// Keeps the lock screen Live Activity in step with the workout.
@MainActor
final class LiveActivityController {
    private typealias WorkoutActivity = Activity<WorkoutActivityAttributes>
    private typealias Content = ActivityContent<WorkoutActivityAttributes.ContentState>

    /// Only the id is kept: `Activity` isn't Sendable, so each task looks it up again.
    private var activityID: String?
    /// Updates run one after another, so a quick skip-then-pause arrives in order.
    private var queue: Task<Void, Never>?

    init() {
        // Clear any activity left over from a previous run of the app.
        enqueue {
            for old in WorkoutActivity.activities {
                await old.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func enqueue(_ work: @escaping @Sendable () async -> Void) {
        let previous = queue
        queue = Task.detached {
            await previous?.value
            await work()
        }
    }

    nonisolated private static func find(_ id: String) -> WorkoutActivity? {
        WorkoutActivity.activities.first { $0.id == id }
    }

    func update(_ timer: WorkoutTimer, config: WorkoutConfig, routineName: String) {
        guard let state = Self.state(of: timer, config: config) else { return }
        let content = Content(state: state, staleDate: nil)

        if let id = activityID {
            enqueue { await Self.find(id)?.update(content) }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            activityID = try? WorkoutActivity.request(
                attributes: WorkoutActivityAttributes(routineName: routineName),
                content: content
            ).id
        }
    }

    /// Shows "Done" briefly, then removes the activity.
    func finish(_ timer: WorkoutTimer, config: WorkoutConfig) {
        guard let id = activityID, let state = Self.state(of: timer, config: config) else { return }
        activityID = nil
        let content = Content(state: state, staleDate: nil)
        enqueue { await Self.find(id)?.end(content, dismissalPolicy: .after(.now + 10)) }
    }

    func end() {
        guard let id = activityID else { return }
        activityID = nil
        enqueue { await Self.find(id)?.end(nil, dismissalPolicy: .immediate) }
    }

    private static func state(of timer: WorkoutTimer, config: WorkoutConfig) -> WorkoutActivityAttributes.ContentState? {
        guard let segment = timer.current else { return nil }
        let remaining = timer.phaseRemaining
        let end = Date.now.addingTimeInterval(remaining)
        return .init(
            phase: timer.phase,
            phaseStart: end.addingTimeInterval(-Double(segment.duration)),
            phaseEnd: end,
            isPaused: timer.state == .paused,
            pausedRemaining: remaining,
            set: segment.set,
            sets: config.sets,
            cycle: segment.cycle,
            cycles: config.cycles
        )
    }
}

import ActivityKit
import Foundation
import os

private let log = Logger(subsystem: "dev.manuelescobar.GymTracker", category: "liveActivity")

/// Where the workout's lock screen state goes. A protocol so tests can see what the
/// lock screen would show.
@MainActor
protocol LiveActivityUpdating: AnyObject {
    func update(_ state: WorkoutActivityAttributes.ContentState, routineName: String)
    func finish(_ state: WorkoutActivityAttributes.ContentState)
    func end()
}

/// Builds what the lock screen shows from the timer. Pure, so it can be tested.
enum ActivityContentBuilder {
    /// How long after a phase should have ended the activity counts as out of date.
    static let staleGrace: TimeInterval = 3

    @MainActor
    static func state(of timer: WorkoutTimer, config: WorkoutConfig, now: Date) -> WorkoutActivityAttributes.ContentState? {
        guard let segment = timer.current else { return nil }
        let remaining = timer.phaseRemaining
        let end = now.addingTimeInterval(remaining)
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

    /// A running phase goes stale shortly after it should have ended, so if an update
    /// never arrives the lock screen says so instead of showing a frozen 0:00.
    static func staleDate(for state: WorkoutActivityAttributes.ContentState) -> Date? {
        guard !state.isPaused, state.phase != .done else { return nil }
        return state.phaseEnd.addingTimeInterval(staleGrace)
    }
}

/// Keeps the lock screen Live Activity in step with the workout.
@MainActor
final class LiveActivityController: LiveActivityUpdating {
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

    func update(_ state: WorkoutActivityAttributes.ContentState, routineName: String) {
        let content = Content(state: state, staleDate: ActivityContentBuilder.staleDate(for: state))
        if let id = activityID {
            enqueue {
                await Self.find(id)?.update(content)
                #if DEBUG
                await Self.reportAcceptance(id: id, sent: state.phase)
                #endif
            }
        } else if ActivityAuthorizationInfo().areActivitiesEnabled {
            do {
                activityID = try WorkoutActivity.request(
                    attributes: WorkoutActivityAttributes(routineName: routineName),
                    content: content
                ).id
            } catch {
                log.error("Live Activity request failed: \(error.localizedDescription)")
            }
        }
    }

    /// Shows "Done" briefly, then removes the activity.
    func finish(_ state: WorkoutActivityAttributes.ContentState) {
        guard let id = activityID else { return }
        activityID = nil
        let content = Content(state: state, staleDate: nil)
        enqueue { await Self.find(id)?.end(content, dismissalPolicy: .after(.now + 10)) }
    }

    func end() {
        guard let id = activityID else { return }
        activityID = nil
        enqueue { await Self.find(id)?.end(nil, dismissalPolicy: .immediate) }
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

    #if DEBUG
    /// iOS can silently refuse an update (it did for audio-only background apps). Reading the
    /// activity back shows whether it took; `scripts/check-live-activity.sh` relies on this line.
    nonisolated private static func reportAcceptance(id: String, sent: Phase) async {
        try? await Task.sleep(for: .seconds(1))
        let shown = find(id)?.content.state.phase
        NSLog("%@", "LiveActivityCheck sent=\(sent.rawValue) shown=\(shown?.rawValue ?? "none") accepted=\(shown == sent)")
    }
    #endif
}

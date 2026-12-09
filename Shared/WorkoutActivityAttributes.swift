import ActivityKit
import Foundation

/// What the lock screen Live Activity shows. Updated only on phase changes and
/// pause/resume; the countdown itself ticks on its own from the dates.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: Phase
        var phaseStart: Date
        var phaseEnd: Date
        var isPaused: Bool
        /// Seconds left in the phase, used while paused.
        var pausedRemaining: Double
        var set: Int
        var sets: Int
        var cycle: Int
        var cycles: Int

        var progress: Double {
            let total = phaseEnd.timeIntervalSince(phaseStart)
            return total > 0 ? min(max(pausedRemaining / total, 0), 1) : 0
        }

        var detail: String {
            if phase == .done { return "Great work" }
            guard set > 0 else { return "\(sets) sets" }
            let base = "Set \(set) of \(sets)"
            return cycles > 1 ? "\(base) · Cycle \(cycle) of \(cycles)" : base
        }
    }

    var routineName: String
}

import HealthKit
import os

private let log = Logger(subsystem: "dev.manuelescobar.GymTracker", category: "workout")

/// Runs a HealthKit workout session while a routine is active.
///
/// iOS refuses Live Activity updates from an app that runs in the background only to
/// play audio. A workout session is real background work, so the lock screen keeps
/// following the phases. No workout builder is attached, so nothing is saved to Health.
@MainActor
final class WorkoutSessionKeeper {
    private let store = HKHealthStore()
    private var session: AnyObject? // HKWorkoutSession, iOS 26+

    var isRunning: Bool { session != nil }

    /// Asks for permission once, then starts the session.
    func start() async {
        guard #available(iOS 26, *), HKHealthStore.isHealthDataAvailable(), session == nil else { return }
        do {
            try await store.requestAuthorization(toShare: [HKObjectType.workoutType()], read: [])
            let configuration = HKWorkoutConfiguration()
            configuration.activityType = .highIntensityIntervalTraining
            configuration.locationType = .indoor
            let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
            session.startActivity(with: .now)
            self.session = session
        } catch {
            log.error("Workout session failed to start: \(error.localizedDescription)")
        }
    }

    func end() {
        guard #available(iOS 26, *), let session = session as? HKWorkoutSession else { return }
        session.end()
        self.session = nil
    }
}

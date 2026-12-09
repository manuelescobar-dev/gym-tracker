import SwiftUI
import UIKit

@main
struct GymTrackerApp: App {
    @State private var model = WorkoutModel()

    var body: some Scene {
        WindowGroup {
            HomeView(model: model)
                .preferredColorScheme(.dark)
        }
    }
}

/// Connects the selected routine, the timer, sound, haptics, the screen and the Live Activity.
@MainActor
@Observable
final class WorkoutModel {
    let store = RoutineStore()
    let timer = WorkoutTimer()
    @ObservationIgnored let usage = UsageStats()
    @ObservationIgnored private let synth = ToneSynth()
    @ObservationIgnored private let liveActivity = LiveActivityController()
    @ObservationIgnored private let haptic = UIImpactFeedbackGenerator(style: .heavy)
    @ObservationIgnored private let lightHaptic = UIImpactFeedbackGenerator(style: .light)

    /// The selected routine's settings. Edits save into the routine right away.
    var config: WorkoutConfig {
        get { store.selected.config }
        set {
            guard newValue != store.selected.config else { return }
            store.selected.config = newValue
            timer.load(newValue)
        }
    }

    var routineName: String {
        get { store.selected.name }
        set { store.selected.name = newValue }
    }

    init() {
        timer.load(store.selected.config)
        timer.onEvent = { [weak self] in self?.handle($0) }
        synth.onInterruption = { [weak self] in self?.pause() }
        ActivityIntentBridge.togglePause = { [weak self] in self?.toggle() }
        ActivityIntentBridge.skip = { [weak self] in self?.skip() }
    }

    // MARK: Routines

    func select(_ id: UUID) {
        guard !timer.isActive else { return }
        store.selectedID = id
        timer.load(store.selected.config)
    }

    func newRoutine() {
        guard !timer.isActive else { return }
        store.duplicateSelected()
        timer.load(store.selected.config)
    }

    func deleteSelectedRoutine() {
        store.delete(store.selectedID)
        timer.load(store.selected.config)
    }

    // MARK: Controls

    func toggle() {
        if timer.state != .running { synth.begin() }
        timer.toggle()
        afterControl()
    }

    func pause() {
        timer.pause()
        afterControl()
    }

    func skip() {
        timer.skip()
        afterControl()
    }

    func back() {
        timer.back()
        afterControl()
    }

    func stop() {
        timer.stop()
        synth.end()
        liveActivity.end()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func afterControl() {
        UIApplication.shared.isIdleTimerDisabled = timer.state == .running
        if timer.isActive { updateActivity() }
    }

    private func updateActivity() {
        liveActivity.update(timer, config: config, routineName: store.selected.displayName)
    }

    // MARK: Events

    private func handle(_ event: WorkoutTimer.Event) {
        switch event {
        case .tick:
            synth.play(.tick)
            lightHaptic.impactOccurred()
        case .phaseStarted(let phase):
            synth.play(cue(for: phase))
            haptic.impactOccurred()
            updateActivity()
        case .finished:
            synth.play(.done)
            haptic.impactOccurred()
            synth.end(after: 2)
            liveActivity.finish(timer, config: config)
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }

    private func cue(for phase: Phase) -> ToneSynth.Cue {
        switch phase {
        case .countdown: .tick
        case .warmup: .warmup
        case .exercise: .exercise
        case .rest: .rest
        case .recovery: .recovery
        case .cooldown: .cooldown
        case .done: .done
        }
    }
}

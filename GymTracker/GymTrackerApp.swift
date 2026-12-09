import SwiftUI
import UIKit

@main
struct GymTrackerApp: App {
    @State private var model = WorkoutModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView(model: model)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.catchUp() }
        }
    }
}

/// Keeps the app running in the background during a workout, in a way iOS accepts
/// for Live Activity updates (background audio alone is refused).
@MainActor
protocol WorkoutRuntime: AnyObject {
    func start() async
    func end()
}

extension WorkoutSessionKeeper: WorkoutRuntime {}

/// Connects the selected routine, the timer, sound, haptics, the screen and the Live Activity.
@MainActor
@Observable
final class WorkoutModel {
    let store: RoutineStore
    let timer: WorkoutTimer
    @ObservationIgnored let usage: UsageStats
    @ObservationIgnored private let synth = ToneSynth()
    @ObservationIgnored private let liveActivity: LiveActivityUpdating
    @ObservationIgnored private let runtime: WorkoutRuntime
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

    init(
        store: RoutineStore = RoutineStore(),
        timer: WorkoutTimer = WorkoutTimer(),
        usage: UsageStats = UsageStats(),
        liveActivity: LiveActivityUpdating = LiveActivityController(),
        runtime: WorkoutRuntime = WorkoutSessionKeeper()
    ) {
        self.store = store
        self.timer = timer
        self.usage = usage
        self.liveActivity = liveActivity
        self.runtime = runtime
        timer.load(store.selected.config)
        timer.onEvent = { [weak self] in self?.handle($0) }
        synth.onInterruption = { [weak self] in self?.audioInterrupted() }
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
        if !timer.isActive { Task { await runtime.start() } }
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
        runtime.end()
        liveActivity.end()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func afterControl() {
        UIApplication.shared.isIdleTimerDisabled = timer.state == .running
        if timer.isActive { updateActivity() }
    }

    /// A phone call or another app took the audio: pause, and say so on the lock screen.
    func audioInterrupted() {
        pause()
    }

    /// The app is back on screen: bring the timer and the lock screen up to date.
    func catchUp() {
        timer.tick()
        if timer.isActive { updateActivity() }
    }

    private func updateActivity() {
        guard let state = ActivityContentBuilder.state(of: timer, config: config, now: .now) else { return }
        liveActivity.update(state, routineName: store.selected.displayName)
    }

    // MARK: Events

    private func handle(_ event: WorkoutTimer.Event) {
        switch event {
        case .tick(let n):
            synth.play(n == 1 ? .finalTick : .tick)
            lightHaptic.impactOccurred()
        case .phaseStarted(let phase):
            synth.play(ToneSynth.Cue(phase: phase))
            haptic.impactOccurred()
            updateActivity()
        case .finished:
            synth.play(.done)
            haptic.impactOccurred()
            synth.end(after: 2)
            runtime.end()
            if let state = ActivityContentBuilder.state(of: timer, config: config, now: .now) {
                liveActivity.finish(state)
            }
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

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

/// Holds the saved config and connects the timer to sound, haptics and the screen.
@MainActor
@Observable
final class WorkoutModel {
    var config: WorkoutConfig {
        didSet {
            guard config != oldValue else { return }
            config.save()
            timer.load(config)
        }
    }

    let timer = WorkoutTimer()
    @ObservationIgnored private let synth = ToneSynth()
    @ObservationIgnored private let haptic = UIImpactFeedbackGenerator(style: .heavy)
    @ObservationIgnored private let lightHaptic = UIImpactFeedbackGenerator(style: .light)

    init() {
        config = WorkoutConfig.load()
        timer.load(config)
        timer.onEvent = { [weak self] in self?.handle($0) }
        synth.onInterruption = { [weak self] in self?.timer.pause() }
    }

    func toggle() {
        if timer.state != .running { synth.begin() }
        timer.toggle()
        UIApplication.shared.isIdleTimerDisabled = timer.state == .running
    }

    func stop() {
        timer.stop()
        synth.end()
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func handle(_ event: WorkoutTimer.Event) {
        switch event {
        case .tick:
            synth.play(.tick)
            lightHaptic.impactOccurred()
        case .phaseStarted(let phase):
            synth.play(cue(for: phase))
            haptic.impactOccurred()
        case .finished:
            synth.play(.done)
            haptic.impactOccurred()
            synth.end(after: 2)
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

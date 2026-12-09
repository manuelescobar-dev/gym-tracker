import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct GymTrackerWidgets: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivity()
    }
}

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LockScreenView(state: context.state, isStale: context.isStale)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    PhaseRing(state: state, lineWidth: 5)
                        .frame(width: 44, height: 44)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 2) {
                        PhaseLabel(state: state)
                        Countdown(state: state, isStale: context.isStale)
                            .font(.system(size: 34, weight: .medium, design: .rounded))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Controls(state: state, size: 40)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(state.detail)
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: state.isPaused ? "pause.fill" : "circle.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(state.phase.color)
            } compactTrailing: {
                Countdown(state: state, isStale: context.isStale)
                    .font(.system(.body, design: .rounded, weight: .semibold))
                    .foregroundStyle(state.phase.color)
                    .frame(maxWidth: 52)
            } minimal: {
                PhaseRing(state: state, lineWidth: 3)
                    .padding(2)
            }
            .keylineTint(state.phase.color)
        }
    }
}

// MARK: - Lock screen

private struct LockScreenView: View {
    let state: WorkoutActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        if isStale {
            StaleView()
        } else {
            content
        }
    }

    private var content: some View {
        HStack(spacing: 16) {
            PhaseRing(state: state, lineWidth: 6)
                .frame(width: 54, height: 54)

            VStack(alignment: .leading, spacing: 2) {
                PhaseLabel(state: state)
                Countdown(state: state)
                    .font(.system(size: 40, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                Text(state.detail)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }

            Spacer(minLength: 8)

            Controls(state: state, size: 46)
        }
    }
}

/// Shown when an update didn't arrive in time, instead of a countdown stuck at 0:00.
private struct StaleView: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "arrow.clockwise.circle.fill")
                .font(.system(size: 34))
                .foregroundStyle(.white.opacity(0.5))
            VStack(alignment: .leading, spacing: 2) {
                Text("Workout running")
                    .font(.system(.headline, design: .rounded))
                    .foregroundStyle(.white)
                Text("Open Gym Tracker to see the current phase")
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Pieces

private struct PhaseLabel: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        Text((state.isPaused ? "Paused" : state.phase.title).uppercased())
            .font(.system(.caption, design: .rounded, weight: .semibold))
            .tracking(1.5)
            .foregroundStyle(state.phase.color)
    }
}

private struct Countdown: View {
    let state: WorkoutActivityAttributes.ContentState
    var isStale = false

    var body: some View {
        Group {
            if isStale {
                Text("–:––")
            } else if state.phase == .done {
                Text("0:00")
            } else if state.isPaused {
                Text(clock(state.pausedRemaining))
            } else {
                Text(timerInterval: state.phaseStart...state.phaseEnd, countsDown: true)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }

    private func clock(_ seconds: Double) -> String {
        let s = max(Int(seconds.rounded(.up)), 0)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

private struct PhaseRing: View {
    let state: WorkoutActivityAttributes.ContentState
    let lineWidth: CGFloat

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: lineWidth)
            if state.isPaused || state.phase == .done {
                Circle()
                    .trim(from: 0, to: state.phase == .done ? 1 : state.progress)
                    .stroke(state.phase.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            } else {
                // Animates on its own between the two dates.
                ProgressView(timerInterval: state.phaseStart...state.phaseEnd, countsDown: true) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .tint(state.phase.color)
            }
        }
    }
}

private struct Controls: View {
    let state: WorkoutActivityAttributes.ContentState
    let size: CGFloat

    var body: some View {
        if state.phase != .done {
            HStack(spacing: 10) {
                Button(intent: TogglePauseIntent()) {
                    Image(systemName: state.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: size * 0.38, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(width: size, height: size)
                        .background(state.phase.color, in: Circle())
                }
                .buttonStyle(.plain)

                Button(intent: SkipPhaseIntent()) {
                    Image(systemName: "forward.end.fill")
                        .font(.system(size: size * 0.34, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: size, height: size)
                        .background(.white.opacity(0.15), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

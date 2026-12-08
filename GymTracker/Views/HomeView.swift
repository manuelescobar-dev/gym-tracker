import SwiftUI

struct HomeView: View {
    @Bindable var model: WorkoutModel
    @State private var showConfig = false

    private var timer: WorkoutTimer { model.timer }
    private var isIdle: Bool { timer.state == .idle }
    private var isActive: Bool { timer.state == .running || timer.state == .paused }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 40)

            ClockRing(
                progress: isIdle ? 1 : timer.phaseProgress,
                color: ringColor,
                label: label,
                seconds: clockSeconds,
                detail: detail
            )
            .frame(maxWidth: 330)
            .padding(.horizontal, 32)

            Text(footer)
                .font(.system(.callout, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .padding(.top, 36)
                .contentTransition(.numericText(countsDown: true))

            Spacer(minLength: 40)

            controls
                .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .sheet(isPresented: $showConfig) {
            ConfigView(config: $model.config)
        }
        #if DEBUG
        .onAppear {
            // Launch flags for simulator screenshots.
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-autostart") { model.toggle() }
            if args.contains("-showConfig") { showConfig = true }
        }
        #endif
    }

    // MARK: Controls

    private var controls: some View {
        HStack(spacing: 44) {
            CircleButton(symbol: "stop.fill", size: 64, enabled: !isIdle) {
                model.stop()
            }

            Button {
                model.toggle()
            } label: {
                Image(systemName: timer.state == .running ? "pause.fill" : "play.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(.black)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 96, height: 96)
                    .background(ringColor, in: Circle())
                    .shadow(color: ringColor.opacity(0.35), radius: 20)
            }
            .buttonStyle(PressStyle())
            .disabled(timer.segments.isEmpty)
            .animation(.easeInOut(duration: 0.4), value: ringColor)
            .accessibilityLabel(timer.state == .running ? "Pause" : "Start")

            CircleButton(symbol: "slider.horizontal.3", size: 64, enabled: !isActive) {
                showConfig = true
            }
            .accessibilityLabel("Configure")
        }
    }

    // MARK: Display values

    private var ringColor: Color {
        isIdle ? Phase.exercise.color : timer.phase.color
    }

    private var label: String {
        switch timer.state {
        case .idle: "Ready"
        case .paused: "Paused"
        default: timer.phase.title
        }
    }

    private var clockSeconds: Int {
        switch timer.state {
        case .idle: Timeline.exerciseTime(model.config)
        case .finished: 0
        default: Int(timer.phaseRemaining.rounded(.up))
        }
    }

    private var detail: String {
        let c = model.config
        switch timer.state {
        case .idle:
            return c.cycles > 1 ? "\(c.sets) sets · \(c.cycles) cycles" : "\(c.sets) sets"
        case .finished:
            return "Great work"
        default:
            guard let segment = timer.current, segment.set > 0 else {
                return timer.phase == .cooldown ? "Last stretch" : "\(c.sets) sets ahead"
            }
            let set = "Set \(segment.set) of \(c.sets)"
            return c.cycles > 1 ? "\(set) · Cycle \(segment.cycle) of \(c.cycles)" : set
        }
    }

    private var footer: String {
        switch timer.state {
        case .idle: "\(Format.short(model.config.exercise)) work · \(Format.short(model.config.rest)) rest"
        case .finished: "Workout complete"
        default: "\(Format.clock(Int(timer.totalRemaining.rounded(.up)))) remaining"
        }
    }
}

private struct CircleButton: View {
    let symbol: String
    let size: CGFloat
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.3)
        .animation(.easeInOut(duration: 0.2), value: enabled)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

import Foundation
import Observation

/// Runs a timeline against the wall clock. Elapsed time is measured from dates,
/// never by counting ticks, so pauses and background stalls stay accurate.
@MainActor
@Observable
final class WorkoutTimer {
    enum State { case idle, running, paused, finished }

    enum Event: Equatable {
        case phaseStarted(Phase)
        /// One of the last three seconds of a phase (3, 2, 1).
        case tick(Int)
        case finished
    }

    private(set) var state: State = .idle
    private(set) var segments: [Segment] = []
    private(set) var elapsed: TimeInterval = 0
    private(set) var index = 0

    /// Called for sounds and haptics.
    @ObservationIgnored var onEvent: ((Event) -> Void)?

    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var resumedAt: Date?
    @ObservationIgnored private var elapsedBeforeResume: TimeInterval = 0
    @ObservationIgnored private var lastWholeSecond: Int?
    @ObservationIgnored private var loop: Task<Void, Never>?

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    // MARK: Derived values

    var totalDuration: Int { segments.last?.end ?? 0 }
    var current: Segment? { segments.indices.contains(index) ? segments[index] : nil }
    var phase: Phase { state == .finished ? .done : (current?.phase ?? .countdown) }

    /// Seconds left in the current phase, fractional.
    var phaseRemaining: TimeInterval {
        guard let current else { return 0 }
        return max(Double(current.end) - elapsed, 0)
    }

    /// 1 at the start of a phase, 0 at its end.
    var phaseProgress: Double {
        guard let current, state != .finished else { return 0 }
        return phaseRemaining / Double(current.duration)
    }

    var totalRemaining: TimeInterval { max(Double(totalDuration) - elapsed, 0) }

    // MARK: Controls

    func load(_ config: WorkoutConfig) {
        stop()
        segments = Timeline.build(config)
    }

    func start() {
        guard !segments.isEmpty else { return }
        if state == .finished || state == .idle { reset() }
        guard state != .running else { return }
        let fresh = elapsed == 0
        state = .running
        resumedAt = now()
        if fresh, let first = segments.first {
            onEvent?(.phaseStarted(first.phase))
            lastWholeSecond = first.duration
        }
        startLoop()
    }

    func pause() {
        guard state == .running else { return }
        tick()
        guard state == .running else { return }
        elapsedBeforeResume = elapsed
        resumedAt = nil
        state = .paused
        loop?.cancel()
    }

    func toggle() { state == .running ? pause() : start() }

    func stop() {
        loop?.cancel()
        reset()
        state = .idle
    }

    // MARK: Ticking

    /// Brings the state up to date with the clock. Public so tests can drive it.
    func tick() {
        guard state == .running, let resumedAt else { return }
        elapsed = elapsedBeforeResume + now().timeIntervalSince(resumedAt)

        if elapsed >= Double(totalDuration) {
            elapsed = Double(totalDuration)
            index = segments.count - 1
            loop?.cancel()
            self.resumedAt = nil
            state = .finished
            onEvent?(.finished)
            return
        }

        let newIndex = segments.lastIndex { Double($0.start) <= elapsed } ?? 0
        if newIndex != index {
            index = newIndex
            lastWholeSecond = segments[index].duration
            onEvent?(.phaseStarted(segments[index].phase))
        }

        let whole = Int(phaseRemaining.rounded(.up))
        if whole != lastWholeSecond {
            lastWholeSecond = whole
            if (1...3).contains(whole) { onEvent?(.tick(whole)) }
        }
    }

    private func reset() {
        elapsed = 0
        elapsedBeforeResume = 0
        resumedAt = nil
        index = 0
        lastWholeSecond = nil
    }

    private func startLoop() {
        loop?.cancel()
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                self?.tick()
            }
        }
    }
}

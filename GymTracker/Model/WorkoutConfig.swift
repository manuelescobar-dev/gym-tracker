import SwiftUI

/// Every duration is in seconds.
struct WorkoutConfig: Codable, Equatable, Sendable {
    var countdown = 3
    var warmup = 30
    var exercise = 45
    var rest = 15
    var sets = 10
    var cycles = 1
    var recovery = 0
    var cooldown = 0

    private static let storageKey = "workoutConfig"

    static func load(from defaults: UserDefaults = .standard) -> WorkoutConfig {
        guard let data = defaults.data(forKey: storageKey),
              let config = try? JSONDecoder().decode(WorkoutConfig.self, from: data)
        else { return WorkoutConfig() }
        return config
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}

/// One editable row of the configure screen.
enum ConfigField: CaseIterable, Identifiable {
    case countdown, warmup, exercise, rest, sets, cycles, recovery, cooldown

    enum Kind { case duration, count }

    var id: Self { self }

    var title: String {
        switch self {
        case .countdown: "Countdown"
        case .warmup: "Warmup"
        case .exercise: "Exercise"
        case .rest: "Rest"
        case .sets: "Sets"
        case .cycles: "Cycles"
        case .recovery: "Recovery Interval"
        case .cooldown: "Cooldown"
        }
    }

    var symbol: String {
        switch self {
        case .countdown: "timer"
        case .warmup: "flame"
        case .exercise: "dumbbell"
        case .rest: "heart"
        case .sets: "forward.end"
        case .cycles: "arrow.triangle.2.circlepath"
        case .recovery: "battery.50percent"
        case .cooldown: "snowflake"
        }
    }

    var tint: Color {
        switch self {
        case .countdown: Phase.countdown.color
        case .warmup: Phase.warmup.color
        case .exercise: Phase.exercise.color
        case .rest: Phase.rest.color
        case .recovery: Phase.recovery.color
        case .cooldown: Phase.cooldown.color
        case .sets, .cycles: .white
        }
    }

    var kind: Kind {
        switch self {
        case .sets, .cycles: .count
        default: .duration
        }
    }

    var keyPath: WritableKeyPath<WorkoutConfig, Int> {
        switch self {
        case .countdown: \.countdown
        case .warmup: \.warmup
        case .exercise: \.exercise
        case .rest: \.rest
        case .sets: \.sets
        case .cycles: \.cycles
        case .recovery: \.recovery
        case .cooldown: \.cooldown
        }
    }

    func formatted(_ value: Int) -> String {
        switch kind {
        case .count: "\(value)"
        case .duration: Format.short(value)
        }
    }
}

enum Format {
    /// "45 sec", "2 min", "2 min, 5 sec", like the settings rows.
    static func short(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        if m == 0 { return "\(s) sec" }
        if s == 0 { return "\(m) min" }
        return "\(m) min, \(s) sec"
    }

    /// "8:10" for the clock.
    static func clock(_ seconds: Int) -> String {
        let s = max(seconds, 0)
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

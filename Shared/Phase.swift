import SwiftUI

enum Phase: String, CaseIterable, Codable, Sendable {
    case countdown, warmup, exercise, rest, recovery, cooldown, done

    var title: String {
        switch self {
        case .countdown: "Get ready"
        case .warmup: "Warmup"
        case .exercise: "Work"
        case .rest: "Rest"
        case .recovery: "Recovery"
        case .cooldown: "Cooldown"
        case .done: "Done"
        }
    }

    var color: Color {
        switch self {
        case .countdown: Color(red: 0.98, green: 0.80, blue: 0.25)
        case .warmup: Color(red: 1.00, green: 0.55, blue: 0.22)
        case .exercise: Color(red: 0.20, green: 0.90, blue: 0.48)
        case .rest: Color(red: 0.30, green: 0.62, blue: 1.00)
        case .recovery: Color(red: 0.68, green: 0.48, blue: 1.00)
        case .cooldown: Color(red: 0.30, green: 0.86, blue: 0.92)
        case .done: Color(red: 0.20, green: 0.90, blue: 0.48)
        }
    }
}

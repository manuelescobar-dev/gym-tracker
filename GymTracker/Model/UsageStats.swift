import Foundation

/// Counts the values you settle on for each setting, so quick picks can show your favorites first.
struct UsageStats {
    private let defaults: UserDefaults
    private static let key = "usageStats"
    static let chipCount = 5

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var counts: [String: [String: Int]] {
        get { defaults.dictionary(forKey: Self.key) as? [String: [String: Int]] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: Self.key) }
    }

    func record(_ value: Int, for field: ConfigField) {
        counts[field.storageKey, default: [:]]["\(value)", default: 0] += 1
    }

    /// Most used values first (ties keep the default order), then defaults, up to `chipCount`.
    func quickPicks(for field: ConfigField) -> [Int] {
        let used = counts[field.storageKey] ?? [:]
        let defaultsList = field.defaultPicks
        let usedValues = used.compactMap { Int($0.key) }

        func rank(_ v: Int) -> Int { defaultsList.firstIndex(of: v) ?? Int.max }
        let candidates = Set(usedValues).union(defaultsList)
        let sorted = candidates.sorted { a, b in
            let ca = used["\(a)"] ?? 0, cb = used["\(b)"] ?? 0
            if ca != cb { return ca > cb }
            if rank(a) != rank(b) { return rank(a) < rank(b) }
            return a < b
        }
        return Array(sorted.prefix(Self.chipCount))
    }
}

extension ConfigField {
    var storageKey: String { title }

    var defaultPicks: [Int] {
        switch self {
        case .countdown: [3, 5, 10]
        case .warmup: [30, 60, 120, 180, 300]
        case .exercise: [20, 30, 45, 60, 90]
        case .rest: [10, 15, 30, 45, 60]
        case .recovery: [30, 60, 90, 120]
        case .cooldown: [60, 120, 180, 300]
        case .sets: [5, 8, 10, 12, 15]
        case .cycles: [1, 2, 3, 4]
        }
    }

    /// Compact label for a chip: "45s", "2m", "1m30s", or a plain count.
    func chipLabel(_ value: Int) -> String {
        guard kind == .duration else { return "\(value)" }
        if value < 60 { return "\(value)s" }
        return value % 60 == 0 ? "\(value / 60)m" : "\(value / 60)m\(value % 60)s"
    }
}

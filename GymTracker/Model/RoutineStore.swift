import Foundation
import Observation

struct Routine: Codable, Identifiable, Equatable, Sendable {
    var id = UUID()
    var name = ""
    var config = WorkoutConfig()

    /// The name, or a summary like "45s · 15s × 10" when it has none.
    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? config.summary : trimmed
    }
}

extension WorkoutConfig {
    var summary: String {
        let short = ConfigField.exercise.chipLabel
        let base = "\(short(exercise)) · \(short(rest)) × \(sets)"
        return cycles > 1 ? "\(base) × \(cycles)" : base
    }
}

/// Saved routines and which one is selected. Always holds at least one.
@MainActor
@Observable
final class RoutineStore {
    private(set) var routines: [Routine]
    var selectedID: UUID { didSet { save() } }

    @ObservationIgnored private let defaults: UserDefaults
    private static let routinesKey = "routines"
    private static let selectedKey = "selectedRoutine"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var loaded = defaults.data(forKey: Self.routinesKey)
            .flatMap { try? JSONDecoder().decode([Routine].self, from: $0) } ?? []
        if loaded.isEmpty {
            // First launch of v2: the v1 settings become the first routine.
            loaded = [Routine(config: WorkoutConfig.load(from: defaults))]
        }
        let saved = defaults.string(forKey: Self.selectedKey).flatMap(UUID.init)
        routines = loaded
        selectedID = loaded.contains { $0.id == saved } ? saved! : loaded[0].id
        save()
    }

    var selected: Routine {
        get { routines.first { $0.id == selectedID } ?? routines[0] }
        set {
            guard let i = routines.firstIndex(where: { $0.id == newValue.id }) else { return }
            routines[i] = newValue
            save()
        }
    }

    /// Copies the selected routine, selects the copy and returns it.
    @discardableResult
    func duplicateSelected() -> Routine {
        let copy = Routine(config: selected.config)
        routines.append(copy)
        selectedID = copy.id
        return copy
    }

    func delete(_ id: UUID) {
        guard routines.count > 1, let i = routines.firstIndex(where: { $0.id == id }) else { return }
        routines.remove(at: i)
        if selectedID == id { selectedID = routines[max(i - 1, 0)].id }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(routines) {
            defaults.set(data, forKey: Self.routinesKey)
        }
        defaults.set(selectedID.uuidString, forKey: Self.selectedKey)
    }
}

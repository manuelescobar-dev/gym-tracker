import AppIntents

/// The Live Activity buttons run these intents in the app's process.
/// The app connects them to its workout here; the widget only references the types.
@MainActor
enum ActivityIntentBridge {
    static var togglePause: (() -> Void)?
    static var skip: (() -> Void)?
}

struct TogglePauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pause or Resume Workout"

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityIntentBridge.togglePause?()
        return .result()
    }
}

struct SkipPhaseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip Phase"

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        ActivityIntentBridge.skip?()
        return .result()
    }
}

import AVFoundation
import XCTest
@testable import GymTracker

/// Uses the real AVAudioSession: a mock would hide exactly the kind of bug this guards against.
@MainActor
final class AudioSessionTests: XCTestCase {
    private let session = AVAudioSession.sharedInstance()

    /// Regression: setting up the engine at launch activated the default (solo) category,
    /// which stopped the user's music before a workout even began.
    func testCreatingTheSynthAtLaunchAlreadyMixesWithOtherAudio() throws {
        try session.setCategory(.soloAmbient) // the state of a freshly launched app
        let synth = ToneSynth()
        _ = synth
        XCTAssertEqual(session.category, .playback)
        XCTAssertTrue(session.categoryOptions.contains(.mixWithOthers),
                      "at launch the app must not take audio away from other apps")
    }

    func testBeginKeepsMixingWithOtherAudio() {
        let synth = ToneSynth()
        synth.begin()
        defer { synth.end() }
        XCTAssertEqual(session.category, .playback)
        XCTAssertTrue(session.categoryOptions.contains(.mixWithOthers))
    }
}

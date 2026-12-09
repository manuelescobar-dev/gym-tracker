import XCTest
@testable import GymTracker

/// Phase cues must be told apart by ear, not just by small pitch differences.
final class CueDesignTests: XCTestCase {
    private enum Direction { case up, down, flat }
    private enum Register { case low, mid, high }

    private struct Signature: Hashable {
        let notes: Int
        let direction: Direction
        let register: Register
    }

    private func signature(_ cue: ToneSynth.Cue) -> Signature {
        let notes = ToneSynth.pattern(for: cue).notes.sorted { $0.start < $1.start }
        let first = notes.first!.freq, last = notes.last!.lastFreq
        let direction: Direction = abs(last - first) < 1 ? .flat : (last > first ? .up : .down)
        let average = notes.map { ($0.freq + $0.lastFreq) / 2 }.reduce(0, +) / Double(notes.count)
        let register: Register = average < 700 ? .low : (average < 1200 ? .mid : .high)
        return Signature(notes: notes.count, direction: direction, register: register)
    }

    private let phaseCues: [ToneSynth.Cue] = [.warmup, .exercise, .rest, .recovery, .cooldown, .done]

    func testEveryPhaseCueHasItsOwnRhythmDirectionAndRegister() {
        let signatures = phaseCues.map(signature)
        XCTAssertEqual(Set(signatures).count, phaseCues.count,
                       "two phases sound alike: \(zip(phaseCues, signatures).map { "\($0): \($1)" })")
    }

    func testWorkAndRestAreOpposites() {
        let work = signature(.exercise), rest = signature(.rest)
        XCTAssertEqual(work.direction, .up)
        XCTAssertEqual(rest.direction, .down)
        XCTAssertNotEqual(work.notes, rest.notes)
    }

    func testEveryPhaseHasACueAndOnlyCountdownSharesTheTick() {
        for phase in Phase.allCases {
            let cue = ToneSynth.Cue(phase: phase)
            if phase == .countdown {
                XCTAssertEqual(cue, .tick)
            } else {
                XCTAssertTrue(phaseCues.contains(cue), "\(phase) has no phase cue")
            }
        }
        XCTAssertEqual(Set(Phase.allCases.filter { $0 != .countdown }.map(ToneSynth.Cue.init)).count,
                       Phase.allCases.count - 1)
    }

    func testFinalTickStandsOutFromTheOthers() {
        XCTAssertGreaterThan(ToneSynth.pattern(for: .finalTick).notes[0].freq,
                             ToneSynth.pattern(for: .tick).notes[0].freq)
    }
}

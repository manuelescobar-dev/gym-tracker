import Foundation

struct Segment: Equatable, Sendable {
    let phase: Phase
    let duration: Int
    /// 1-based set and cycle; 0 for phases outside the sets.
    let set: Int
    let cycle: Int
    /// Seconds from the start of the workout.
    let start: Int

    var end: Int { start + duration }
}

enum Timeline {
    /// countdown → warmup → per cycle: (exercise → rest) × sets, recovery between cycles → cooldown.
    /// Zero-length phases are left out. The rest after a cycle's last set is dropped
    /// when a recovery or cooldown comes right after it.
    static func build(_ c: WorkoutConfig) -> [Segment] {
        var segments: [Segment] = []
        var clock = 0

        func add(_ phase: Phase, _ duration: Int, set: Int = 0, cycle: Int = 0) {
            guard duration > 0 else { return }
            segments.append(Segment(phase: phase, duration: duration, set: set, cycle: cycle, start: clock))
            clock += duration
        }

        add(.countdown, c.countdown)
        add(.warmup, c.warmup)

        let sets = max(c.sets, 1), cycles = max(c.cycles, 1)
        for cycle in 1...cycles {
            let isLastCycle = cycle == cycles
            for set in 1...sets {
                add(.exercise, c.exercise, set: set, cycle: cycle)
                let next = isLastCycle ? c.cooldown : c.recovery
                if !(set == sets && next > 0) {
                    add(.rest, c.rest, set: set, cycle: cycle)
                }
            }
            if !isLastCycle {
                add(.recovery, c.recovery, cycle: cycle)
            }
        }

        add(.cooldown, c.cooldown)
        return segments
    }

    /// Total time as shown in settings: everything except the countdown.
    static func exerciseTime(_ c: WorkoutConfig) -> Int {
        build(c).filter { $0.phase != .countdown }.reduce(0) { $0 + $1.duration }
    }
}

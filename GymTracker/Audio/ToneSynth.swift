import AVFoundation
import os

private let log = Logger(subsystem: "dev.manuelescobar.GymTracker", category: "audio")

/// Makes every cue in code (no audio files) and keeps the audio session alive
/// during a workout, so cues still play with the screen locked.
@MainActor
final class ToneSynth {
    enum Cue: CaseIterable {
        case tick, finalTick, warmup, exercise, rest, recovery, cooldown, done

        /// The cue that announces a phase. The countdown phase starts on a tick.
        init(phase: Phase) {
            switch phase {
            case .countdown: self = .tick
            case .warmup: self = .warmup
            case .exercise: self = .exercise
            case .rest: self = .rest
            case .recovery: self = .recovery
            case .cooldown: self = .cooldown
            case .done: self = .done
            }
        }
    }

    /// Called when a phone call or another app takes over the audio.
    var onInterruption: (() -> Void)?

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let keepAlive = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    private var observer: NSObjectProtocol?
    private var pendingEnd: Task<Void, Never>?

    init() {
        // Choose "play over other audio" before the engine is touched: setting up the
        // engine otherwise activates the default solo category, which stops the user's music.
        Self.configureSession()

        engine.attach(player)
        engine.attach(keepAlive)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.connect(keepAlive, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1
        for cue in Cue.allCases {
            buffers[cue] = render(cue)
        }

        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated { self?.onInterruption?() }
        }
    }

    private static func configureSession() {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        } catch {
            log.error("Audio session category failed: \(error.localizedDescription)")
        }
    }

    /// Start of a workout: turn on the session and loop silence to stay alive in background.
    func begin() {
        pendingEnd?.cancel()
        let session = AVAudioSession.sharedInstance()
        if !session.categoryOptions.contains(.mixWithOthers) { Self.configureSession() }
        do {
            try session.setActive(true)
        } catch {
            log.error("Audio session activation failed: \(error.localizedDescription)")
            return
        }
        guard !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            log.error("Audio engine failed to start: \(error.localizedDescription)")
            return
        }
        if let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4_410) {
            silence.frameLength = 4_410 // zero-filled
            keepAlive.scheduleBuffer(silence, at: nil, options: .loops)
            keepAlive.play()
        }
        player.play()
    }

    /// End of a workout. Lets the last cue ring out before letting go of the session.
    func end(after delay: TimeInterval = 0) {
        pendingEnd?.cancel()
        pendingEnd = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, !Task.isCancelled else { return }
            self.keepAlive.stop()
            self.player.stop()
            self.engine.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    func play(_ cue: Cue) {
        guard engine.isRunning, let buffer = buffers[cue] else { return }
        player.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    // MARK: Synthesis

    /// Tone color. Bright cuts through noise; pure and soft are calmer.
    enum Timbre { case bright, pure, soft }

    struct Note {
        var freq: Double
        /// Pitch at the end of the note, for slides. Same as `freq` when nil.
        var endFreq: Double?
        var start: Double
        var length: Double
        var gain: Double = 1

        var lastFreq: Double { endFreq ?? freq }
    }

    struct Pattern {
        var notes: [Note]
        var timbre: Timbre
        var peak: Float = 0.95
    }

    /// Each phase differs in rhythm (note count), direction and register, not just pitch,
    /// so you can tell what started without looking.
    nonisolated static func pattern(for cue: Cue) -> Pattern {
        switch cue {
        case .tick: // tiny click
            Pattern(notes: [Note(freq: 1760, start: 0, length: 0.05)], timbre: .bright, peak: 0.7)
        case .finalTick: // the "1": a little higher and longer
            Pattern(notes: [Note(freq: 2349, start: 0, length: 0.09)], timbre: .bright, peak: 0.8)
        case .exercise: // "Go!": three quick rising notes, last one held, high and bright
            Pattern(notes: [Note(freq: 1319, start: 0, length: 0.09),
                            Note(freq: 1760, start: 0.11, length: 0.09),
                            Note(freq: 2349, start: 0.22, length: 0.42)], timbre: .bright)
        case .rest: // breathe out: one long, soft downward slide
            Pattern(notes: [Note(freq: 880, endFreq: 587, start: 0, length: 0.75)], timbre: .pure)
        case .warmup: // two even mid beeps
            Pattern(notes: [Note(freq: 1047, start: 0, length: 0.16),
                            Note(freq: 1047, start: 0.28, length: 0.16)], timbre: .soft)
        case .recovery: // two slow, low pulses
            Pattern(notes: [Note(freq: 523, start: 0, length: 0.3),
                            Note(freq: 523, start: 0.45, length: 0.3)], timbre: .soft)
        case .cooldown: // three slow notes stepping down, low
            Pattern(notes: [Note(freq: 659, start: 0, length: 0.3),
                            Note(freq: 523, start: 0.34, length: 0.3),
                            Note(freq: 392, start: 0.68, length: 0.55)], timbre: .pure)
        case .done: // rising arpeggio that lands on a chord
            Pattern(notes: [1047, 1319, 1568, 2093].enumerated().map { i, f in
                                Note(freq: f, start: Double(i) * 0.1, length: 0.14)
                            } + [1047, 1319, 1568, 2093].map { f in
                                Note(freq: f, start: 0.45, length: 1.2, gain: 0.7)
                            }, timbre: .bright)
        }
    }

    /// Renders a cue and scales it so its loudest sample hits the pattern's peak.
    private func render(_ cue: Cue) -> AVAudioPCMBuffer? {
        let pattern = Self.pattern(for: cue)
        let rate = format.sampleRate
        let duration = pattern.notes.map { $0.start + $0.length }.max() ?? 0
        let frames = AVAudioFrameCount(duration * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames

        for note in pattern.notes {
            let first = Int(note.start * rate)
            let count = Int(note.length * rate)
            var phase = 0.0
            for i in 0..<count where first + i < Int(frames) {
                let t = Double(i) / rate
                let progress = Double(i) / Double(count)
                let freq = note.freq + (note.lastFreq - note.freq) * progress
                phase += 2 * Double.pi * freq / rate
                let attack = min(t / 0.004, 1)
                let decay = pattern.timbre == .pure ? 1 - 0.6 * progress : exp(-t * 4.5 / note.length)
                let release = min(Double(count - i) / (0.012 * rate), 1)
                let wave: Double = switch pattern.timbre {
                case .bright: sin(phase) + 0.5 * sin(2 * phase) + 0.3 * sin(3 * phase) + 0.15 * sin(4 * phase)
                case .pure: sin(phase) + 0.1 * sin(2 * phase)
                case .soft: sin(phase) + 0.25 * sin(3 * phase)
                }
                out[first + i] += Float(wave * attack * decay * release * note.gain)
            }
        }

        var loudest: Float = 0
        for i in 0..<Int(frames) { loudest = max(loudest, abs(out[i])) }
        if loudest > 0 {
            let scale = pattern.peak / loudest
            for i in 0..<Int(frames) { out[i] *= scale }
        }
        return buffer
    }
}

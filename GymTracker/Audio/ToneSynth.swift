import AVFoundation

/// Makes every cue in code (no audio files) and keeps the audio session alive
/// during a workout, so cues still play with the screen locked.
@MainActor
final class ToneSynth {
    enum Cue: CaseIterable {
        case tick, warmup, exercise, rest, recovery, cooldown, done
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
        engine.attach(player)
        engine.attach(keepAlive)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.connect(keepAlive, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 1
        for cue in Cue.allCases {
            buffers[cue] = render(Self.notes(for: cue), peak: cue == .tick ? 0.75 : 0.95)
        }

        observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated { self?.onInterruption?() }
        }
    }

    /// Start of a workout: turn on the session and loop silence to stay alive in background.
    func begin() {
        pendingEnd?.cancel()
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
        guard !engine.isRunning else { return }
        do { try engine.start() } catch { return }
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

    private struct Note {
        var freq: Double
        var start: Double
        var length: Double
        var gain: Double = 1
    }

    /// Plays a motif twice ("ding-ding"), so a cue is hard to miss in a loud gym.
    private static func twice(_ notes: [Note], gap: Double) -> [Note] {
        let span = (notes.map { $0.start + $0.length }.max() ?? 0) * 0.55 + gap
        return notes + notes.map { Note(freq: $0.freq, start: $0.start + span, length: $0.length, gain: $0.gain) }
    }

    /// Pitches sit around 1–2.5 kHz, where the ear is most sensitive and gym noise is thinner.
    private static func notes(for cue: Cue) -> [Note] {
        switch cue {
        case .tick: // short, sharp blip
            [Note(freq: 1760, start: 0, length: 0.08)]
        case .exercise: // bright, rising
            twice([Note(freq: 1568, start: 0, length: 0.14), Note(freq: 2093, start: 0.11, length: 0.3)], gap: 0.08)
        case .rest: // falling
            twice([Note(freq: 1319, start: 0, length: 0.16), Note(freq: 988, start: 0.13, length: 0.34)], gap: 0.08)
        case .warmup: // even, single pitch
            twice([Note(freq: 1175, start: 0, length: 0.3)], gap: 0.06)
        case .recovery: // low triple pulse
            [Note(freq: 784, start: 0, length: 0.13), Note(freq: 784, start: 0.18, length: 0.13),
             Note(freq: 1047, start: 0.36, length: 0.35)]
        case .cooldown: // slow falling triad
            [Note(freq: 1568, start: 0, length: 0.3),
             Note(freq: 1319, start: 0.22, length: 0.3),
             Note(freq: 1047, start: 0.44, length: 0.6)]
        case .done: // major chord, rolled
            [Note(freq: 1047, start: 0, length: 1.4),
             Note(freq: 1319, start: 0.08, length: 1.3),
             Note(freq: 1568, start: 0.16, length: 1.2),
             Note(freq: 2093, start: 0.24, length: 1.1, gain: 0.8)]
        }
    }

    /// Renders the notes and scales the result so its loudest sample hits `peak`.
    private func render(_ notes: [Note], peak: Float) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let duration = notes.map { $0.start + $0.length }.max() ?? 0
        let frames = AVAudioFrameCount(duration * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames

        for note in notes {
            let first = Int(note.start * rate)
            let count = Int(note.length * rate)
            for i in 0..<count where first + i < Int(frames) {
                let t = Double(i) / rate
                let attack = min(t / 0.003, 1)
                let decay = exp(-t * 4.5 / note.length)
                let release = min(Double(count - i) / (0.008 * rate), 1)
                let phase = 2 * Double.pi * note.freq * t
                // Strong upper harmonics give a bright bell that cuts through noise.
                let wave = sin(phase) + 0.5 * sin(2 * phase) + 0.3 * sin(3 * phase) + 0.15 * sin(4 * phase)
                out[first + i] += Float(wave * attack * decay * release * note.gain)
            }
        }

        var loudest: Float = 0
        for i in 0..<Int(frames) { loudest = max(loudest, abs(out[i])) }
        if loudest > 0 {
            let scale = peak / loudest
            for i in 0..<Int(frames) { out[i] *= scale }
        }
        return buffer
    }
}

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
        for cue in Cue.allCases { buffers[cue] = render(Self.notes(for: cue)) }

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
        var gain: Double = 0.5
    }

    private static func notes(for cue: Cue) -> [Note] {
        switch cue {
        case .tick: // short neutral blip
            [Note(freq: 880, start: 0, length: 0.09, gain: 0.35)]
        case .exercise: // bright, rising
            [Note(freq: 784, start: 0, length: 0.16), Note(freq: 1175, start: 0.13, length: 0.38)]
        case .rest: // soft, falling
            [Note(freq: 659, start: 0, length: 0.22, gain: 0.4), Note(freq: 440, start: 0.18, length: 0.5, gain: 0.4)]
        case .warmup: // warm single tone
            [Note(freq: 523, start: 0, length: 0.6, gain: 0.45)]
        case .recovery: // low double pulse
            [Note(freq: 392, start: 0, length: 0.16), Note(freq: 392, start: 0.22, length: 0.3)]
        case .cooldown: // slow falling triad
            [Note(freq: 784, start: 0, length: 0.3, gain: 0.35),
             Note(freq: 659, start: 0.22, length: 0.3, gain: 0.35),
             Note(freq: 523, start: 0.44, length: 0.6, gain: 0.35)]
        case .done: // major chord chime, rolled
            [Note(freq: 523, start: 0, length: 1.3, gain: 0.3),
             Note(freq: 659, start: 0.08, length: 1.2, gain: 0.3),
             Note(freq: 784, start: 0.16, length: 1.1, gain: 0.3),
             Note(freq: 1047, start: 0.24, length: 1.0, gain: 0.25)]
        }
    }

    private func render(_ notes: [Note]) -> AVAudioPCMBuffer? {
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
                let attack = min(t / 0.006, 1)
                let decay = exp(-t * 5.5 / note.length)
                let release = min(Double(count - i) / (0.01 * rate), 1)
                let phase = 2 * Double.pi * note.freq * t
                // A sine with a little octave and fifth on top sounds like a soft bell.
                let wave = sin(phase) + 0.25 * sin(2 * phase) + 0.08 * sin(3 * phase)
                out[first + i] += Float(wave * attack * decay * release * note.gain * 0.6)
            }
        }
        return buffer
    }
}

import AVFoundation

/// Mechanical tape-player sounds, synthesised in code (no audio files):
/// key clunks, motor spin-up and wind-down, a winding whir for Rew/FF, and the door popping open.
/// They mix over whatever the Music app is playing instead of interrupting it.
final class TapeSounds {
    enum Cue: CaseIterable { case keyDown, keyUp, motorStart, motorStop, door }

    var enabled = true {
        didSet { if !enabled { setWinding(false) } }
    }

    private let engine: AVAudioEngine
    private let format: AVAudioFormat
    private var pool: [AVAudioPlayerNode] = []
    private var next = 0
    private let windNode = AVAudioPlayerNode()
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    private var windBuffer: AVAudioPCMBuffer?
    private var winding = false

    private static let rate = 44_100.0

    init() {
        // As with the hiss: set the mixing category before the engine touches the audio hardware,
        // or it sets up under the default solo category and interrupts the Music app.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        engine = AVAudioEngine()
        format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 2)!
        for _ in 0..<4 {
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            pool.append(node)
        }
        engine.attach(windNode)
        engine.connect(windNode, to: engine.mainMixerNode, format: format)
        for cue in Cue.allCases { buffers[cue] = Self.make(cue, format: format) }
        windBuffer = Self.makeWind(format: format)
        // Start now rather than on the first key press, so starting the engine never coincides with the music starting.
        _ = ensureRunning()
    }

    func play(_ cue: Cue, after delay: TimeInterval = 0) {
        guard enabled, let buffer = buffers[cue] else { return }
        if delay > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in self?.play(cue) }
            return
        }
        guard ensureRunning() else { return }
        let node = pool[next]
        next = (next + 1) % pool.count
        node.stop()
        node.scheduleBuffer(buffer, at: nil, options: .interrupts)
        node.play()
    }

    /// The whir while Rew or FF is held.
    func setWinding(_ on: Bool) {
        let on = on && enabled
        guard on != winding else { return }
        winding = on
        if on {
            guard ensureRunning(), let buffer = windBuffer else { winding = false; return }
            windNode.stop()
            windNode.volume = 1
            windNode.scheduleBuffer(buffer, at: nil, options: .loops)
            windNode.play()
        } else {
            windNode.stop()
        }
    }

    private func ensureRunning() -> Bool {
        if engine.isRunning { return true }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            try engine.start()
            return true
        } catch {
            return false
        }
    }

    // MARK: Synthesis

    private static func render(_ seconds: Double, format: AVAudioFormat, gain: Float = 0.6, _ sample: (Float) -> Float) -> AVAudioPCMBuffer {
        let frames = AVAudioFrameCount(seconds * rate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        let left = buffer.floatChannelData![0], right = buffer.floatChannelData![1]
        for i in 0..<Int(frames) {
            let t = Float(Double(i) / rate)
            // Short fade at the very end so nothing ends on a click of its own.
            let tail = min(1, Float(Int(frames) - i) / 64)
            let v = max(-1, min(1, sample(t) * gain * tail))
            left[i] = v
            right[i] = v
        }
        return buffer
    }

    private static let twoPi = Float.pi * 2

    private static func make(_ cue: Cue, format: AVAudioFormat) -> AVAudioPCMBuffer {
        switch cue {
        case .keyDown:
            // Low thump of the key bottoming out, a bright contact click, then the latch catching.
            var lp: Float = 0
            return render(0.13, format: format) { t in
                let thump = sinf(twoPi * 85 * t) * expf(-t / 0.025) * 0.9
                let n = Float.random(in: -1...1)
                lp += 0.35 * (n - lp)
                let click = (n - lp) * expf(-t / 0.004) * 0.7
                let t2 = t - 0.024
                let latch: Float = t2 > 0
                    ? Float.random(in: -1...1) * expf(-t2 / 0.003) * 0.35 + sinf(twoPi * 1400 * t2) * expf(-t2 / 0.01) * 0.2
                    : 0
                return thump + click + latch
            }
        case .keyUp:
            // Lighter click of a key springing back.
            return render(0.07, format: format, gain: 0.45) { t in
                Float.random(in: -1...1) * expf(-t / 0.003) * 0.5 + sinf(twoPi * 900 * t) * expf(-t / 0.012) * 0.3
            }
        case .motorStart:
            // Capstan motor spinning up to speed.
            var phase: Float = 0
            return render(0.38, format: format, gain: 0.3) { t in
                let f = 40 + 90 * (1 - expf(-t / 0.08))
                phase += twoPi * f / Float(rate)
                let env = min(1, t / 0.02) * (t < 0.2 ? 1 : max(0, 1 - (t - 0.2) / 0.18))
                return (sinf(phase) + 0.35 * sinf(phase * 2) + 0.15 * Float.random(in: -1...1)) * env
            }
        case .motorStop:
            // Motor winding down.
            var phase: Float = 0
            return render(0.6, format: format, gain: 0.3) { t in
                let f = 130 * expf(-t / 0.18) + 18
                phase += twoPi * f / Float(rate)
                return (sinf(phase) + 0.3 * sinf(phase * 2)) * expf(-t / 0.22)
            }
        case .door:
            // Latch release and a short springy wobble as the door swings open.
            return render(0.3, format: format, gain: 0.5) { t in
                let click = Float.random(in: -1...1) * expf(-t / 0.004) * 0.6
                let f = 520 * (1 + 0.04 * sinf(twoPi * 28 * t))
                let spring = sinf(twoPi * f * t) * expf(-t / 0.06) * 0.35
                return click + spring
            }
        }
    }

    /// One second of motor whir that loops seamlessly (whole-number frequencies).
    private static func makeWind(format: AVAudioFormat) -> AVAudioPCMBuffer {
        var lp: Float = 0
        return render(1.0, format: format, gain: 0.16) { t in
            let am = 0.85 + 0.15 * sinf(twoPi * 13 * t)
            let tone = sinf(twoPi * 260 * t) + 0.4 * sinf(twoPi * 520 * t) + 0.2 * sinf(twoPi * 780 * t)
            lp += 0.2 * (Float.random(in: -1...1) - lp)
            return (tone * 0.6 + lp * 1.5) * am
        }
    }
}

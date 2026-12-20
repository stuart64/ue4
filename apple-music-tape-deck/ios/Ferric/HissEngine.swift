import AVFoundation

/// Generates tape hiss (filtered pink noise) in the app's own audio engine.
/// Apple Music audio is protected, so hiss is layered alongside it rather than processed into it.
final class HissEngine {
    private final class State {
        var gain: Float = 0
        var target: Float = 0
        var b0: Float = 0, b1: Float = 0, b2: Float = 0
        var hpX: Float = 0, hpY: Float = 0
    }

    private let engine: AVAudioEngine
    private let state = State()
    private var keepAlive = false
    private var stopping = false

    init() {
        // Set the mixing category before the engine touches the audio hardware. Otherwise the
        // engine sets up under the default solo category and starting it pauses the Music app.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        engine = AVAudioEngine()
        let format = engine.outputNode.inputFormat(forBus: 0)
        let st = state
        let source = AVAudioSourceNode { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            for frame in 0..<Int(frameCount) {
                // Paul Kellet's economy pink noise, then a one-pole high-pass for the "sss".
                let white = Float.random(in: -1...1)
                st.b0 = 0.99765 * st.b0 + white * 0.0990460
                st.b1 = 0.96300 * st.b1 + white * 0.2965164
                st.b2 = 0.57000 * st.b2 + white * 1.0526913
                let pink = (st.b0 + st.b1 + st.b2 + white * 0.1848) * 0.12
                st.hpY = 0.86 * (st.hpY + pink - st.hpX)
                st.hpX = pink
                st.gain += (st.target - st.gain) * 0.0005
                let sample = st.hpY * st.gain
                for buffer in buffers {
                    buffer.mData?.assumingMemoryBound(to: Float.self)[frame] = sample
                }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: format.sampleRate, channels: 2))
    }

    /// level: 0…1 from the Hiss fader. active: whether the tape is moving (or Noise is latched).
    /// keepAlive: keep the engine running silently, so iOS keeps Ferric awake in the background
    /// (needed to catch song changes for voice breaks).
    func update(level: Double, active: Bool, keepAlive: Bool = false) {
        let target = active ? Float(level * level) * 0.35 : 0
        state.target = target
        self.keepAlive = keepAlive
        if target > 0 || keepAlive {
            stopping = false
            guard !engine.isRunning else { return }
            do {
                // Mix with the Music app instead of interrupting it.
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
                try AVAudioSession.sharedInstance().setActive(true)
                try engine.start()
            } catch {}
        } else if engine.isRunning && !stopping {
            // Let the fade finish before stopping the engine.
            stopping = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                guard let self, self.stopping else { return }
                self.stopping = false
                guard self.state.target == 0, !self.keepAlive, self.engine.isRunning else { return }
                self.engine.pause()
            }
        }
    }
}

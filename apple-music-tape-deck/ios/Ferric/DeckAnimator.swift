import SwiftUI
import MediaPlayer
import UIKit
import QuartzCore

/// Everything the deck draws in one frame.
struct DeckFrame {
    var title = "Blank tape"
    var artist = "Press Eject to load"
    var artwork: UIImage?
    var time: TimeInterval = 0
    var duration: TimeInterval = 0
    var progress: Double = 0
    var reelAngleL: Double = 0
    var reelAngleR: Double = 0
    var packL: Double = 42
    var packR: Double = 19
    var vuL: Double = -20
    var vuR: Double = -20
    var counter = 0
    var isPlaying = false
    var seek = 0           // -1 rewinding, 1 fast-forwarding
}

/// Runs the deck's mechanics at display rate: reels, tape packs, counter and meters.
@MainActor
final class DeckAnimator: NSObject, ObservableObject {
    @Published private(set) var frame = DeckFrame()
    @Published var hissLevel: Double = UserDefaults.standard.object(forKey: "hissLevel") as? Double ?? 0.25 {
        didSet { UserDefaults.standard.set(hissLevel, forKey: "hissLevel") }
    }
    @Published var noiseLatched = false
    /// 0 Normal, 1 Chrome, 2 Metal: better tape, less hiss.
    @Published var tapeType: Int = UserDefaults.standard.integer(forKey: "tapeType") {
        didSet { UserDefaults.standard.set(tapeType, forKey: "tapeType") }
    }
    /// 0 off, 1 NR, 2 NR+: noise reduction, which cuts the hiss further.
    @Published var noiseReduction: Int = UserDefaults.standard.integer(forKey: "noiseReduction") {
        didSet { UserDefaults.standard.set(noiseReduction, forKey: "noiseReduction") }
    }
    /// Mechanical key, motor and door sounds.
    @Published var keySounds: Bool = UserDefaults.standard.object(forKey: "keySounds") as? Bool ?? true {
        didSet { UserDefaults.standard.set(keySounds, forKey: "keySounds"); sounds.enabled = keySounds }
    }
    let sounds = TapeSounds()
    /// Set by the app so the deck can show voice breaks.
    weak var music: MusicController?
    private var hissScale: Double {
        [1.0, 0.6, 0.35][min(2, max(0, tapeType))] * [1.0, 0.4, 0.18][min(2, max(0, noiseReduction))]
    }
    private var primed = false
    private var joltLeft = 0.0

    /// The phone was jolted: wobble the reels (and, through MusicController, the music).
    func jolt(strength: Double) {
        guard frame.isPlaying || frame.seek != 0 else { return }
        joltLeft = 0.5 * min(1, strength)
    }
    private var wasPlaying = false
    private var wasWinding = false

    private let player = MPMusicPlayerController.systemMusicPlayer
    private let hiss = HissEngine()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var speed = 0.0
    private var counterZero: TimeInterval = 0
    private var phase = 0.0
    private var lastItemID: MPMediaEntityPersistentID?
    private var cachedArtwork: UIImage?

    override init() {
        super.init()
        sounds.enabled = keySounds
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func resetCounter() { counterZero = player.currentPlaybackTime }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let dt = last == 0 ? 1.0 / 60 : min(0.1, now - last)
        last = now

        var f = frame
        let state = player.playbackState
        f.isPlaying = state == .playing
        f.seek = music?.winding ?? (state == .seekingForward ? 1 : state == .seekingBackward ? -1 : 0)

        let item = player.nowPlayingItem
        if let item {
            f.title = item.title ?? "Untitled"
            f.artist = item.artist ?? ""
            if item.persistentID != lastItemID {
                // Reading artwork is slow, so only do it when the song changes.
                lastItemID = item.persistentID
                counterZero = 0
                cachedArtwork = item.artwork?.image(at: CGSize(width: 600, height: 600))   // big enough for the picture label
            }
            f.artwork = cachedArtwork
            f.duration = item.playbackDuration
        } else {
            f.title = "Blank tape"; f.artist = "Press Eject to load"; f.artwork = nil; f.duration = 0
            lastItemID = nil
        }
        let t = player.currentPlaybackTime
        f.time = item == nil || !t.isFinite ? 0 : t
        // A voice break is playing: keep the reels turning and show it on the label.
        if let clip = music?.breakNow, let music {
            f.isPlaying = true
            f.seek = 0
            f.title = "Voice break"
            f.artist = clip.name
            f.time = music.breakTime
            f.duration = music.breakDuration
        }
        f.progress = f.duration > 0 ? min(1, max(0, f.time / f.duration)) : 0

        // Tape packs: the area of tape is conserved as it moves from left to right.
        let rMin = 19.0, rMax = 42.0, area = rMax * rMax - rMin * rMin
        f.packL = (rMin * rMin + area * (1 - f.progress)).squareRoot()
        f.packR = (rMin * rMin + area * f.progress).squareRoot()

        // Capstan speed eases in and out, so the reels spin up and coast down.
        // While playing, follow the real playback rate so the reels spool up and slow down with the music.
        let rate = Double(player.currentPlaybackRate)
        let target = f.seek != 0 ? Double(f.seek) * 9 : (f.isPlaying ? (rate > 0 && music?.breakNow == nil ? min(1.2, rate) : 1) : 0)
        speed += (target - speed) * min(1, dt * 6)
        // After a jolt the reels lurch and settle.
        if joltLeft > 0 {
            joltLeft = max(0, joltLeft - dt)
            speed += sin(joltLeft * 40) * joltLeft * 6 * dt * 60 * 0.05
        }
        let travel = 60 * speed * dt
        f.reelAngleL -= travel / f.packL * 57.2958
        f.reelAngleR -= travel / f.packR * 57.2958

        f.counter = Int(max(0, f.time - counterZero) * 1.25) % 1000

        // Apple Music doesn't share audio levels with apps, so the needles are animated, not measured.
        var levelL = -20.0, levelR = -20.0
        if f.isPlaying {
            phase += dt
            let base = 0.18 + 0.08 * sin(phase * 2.1) + 0.05 * sin(phase * 7.3)
            levelL = 20 * log10((base + .random(in: 0...0.06)) * 3.2)
            levelR = 20 * log10((base * 0.92 + .random(in: 0...0.06)) * 3.2)
        } else if noiseLatched {
            levelL = -16 + hissLevel * 6 + .random(in: -0.5...0.5)
            levelR = -16 + hissLevel * 6 + .random(in: -0.5...0.5)
        }
        f.vuL += (min(3.5, levelL) - f.vuL) * min(1, dt * (levelL > f.vuL ? 9 : 4))
        f.vuR += (min(3.5, levelR) - f.vuR) * min(1, dt * (levelR > f.vuR ? 9 : 4))

        // Keep the hiss engine running while the app is open (silently when not needed), so it never starts
        // at the same moment as the music: starting an audio engine can make other audio hiccup.
        let open = UIApplication.shared.applicationState == .active
        hiss.update(level: hissLevel * hissScale, active: f.isPlaying || noiseLatched, keepAlive: open || (music?.needsBackground ?? false))

        // Motor sounds follow the real player state, whichever way it changed.
        if primed {
            if f.isPlaying != wasPlaying { sounds.play(f.isPlaying ? .motorStart : .motorStop) }
            if (f.seek != 0) != wasWinding { sounds.setWinding(f.seek != 0) }
        }
        primed = true
        wasPlaying = f.isPlaying
        wasWinding = f.seek != 0
        frame = f
    }
}

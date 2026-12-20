import Foundation
import MediaPlayer
import AVFoundation

/// One playlist from the user's library, ready to show on the tape shelf.
struct TapePlaylist: Identifiable {
    let id: MPMediaEntityPersistentID
    let name: String
    let count: Int
    let artwork: UIImage?
    let playlist: MPMediaPlaylist
}

/// Plays the user's library playlists through the Music app's own player (MediaPlayer framework).
/// This needs no paid developer account and no MusicKit setup: only permission to read the media library.
@MainActor
final class MusicController: ObservableObject {
    @Published var authStatus: MPMediaLibraryAuthorizationStatus = MPMediaLibrary.authorizationStatus()
    @Published var playlists: [TapePlaylist] = []
    @Published var message: String?
    @Published var busy = false

    /// The Music app's player: Ferric controls and shows whatever it is playing.
    let player = MPMusicPlayerController.systemMusicPlayer

    var isAuthorized: Bool { authStatus == .authorized }

    /// Spin the music up on Play and slow it down on Stop, like a tape motor.
    @Published var spool: Bool = UserDefaults.standard.object(forKey: "spool") as? Bool ?? true {
        didSet { UserDefaults.standard.set(spool, forKey: "spool") }
    }
    /// Also bend the music's pitch while spooling. Off by default: each speed change makes the Music app
    /// re-time its audio, which can stutter.
    /// A quick jolt of the phone makes the music warble.
    @Published var wobbleOnShake: Bool = UserDefaults.standard.object(forKey: "wobbleOnShake") as? Bool ?? true {
        didSet { UserDefaults.standard.set(wobbleOnShake, forKey: "wobbleOnShake") }
    }
    /// -1 rewinding, 1 fast-forwarding, 0 not winding. Winding is done here rather than with the
    /// Music app's own seeking, so it works from any state and carries on across songs.
    @Published private(set) var winding = 0
    private var windTimer: Timer?
    private var lastWobble = Date.distantPast
    @Published var bendPitch: Bool = UserDefaults.standard.bool(forKey: "bendPitch") {
        didSet { UserDefaults.standard.set(bendPitch, forKey: "bendPitch") }
    }
    private var rampTask: Task<Void, Never>?

    // MARK: Voice breaks

    let breaks = VoiceBreakStore()
    /// The playlist Ferric loaded, so breaks can be matched to its songs.
    @Published private(set) var currentTape: TapePlaylist?
    /// The voice break playing right now, if any.
    @Published private(set) var breakNow: VoiceRecording?
    private var breakPlayer: AVAudioPlayer?
    private var breakDelegate: BreakDelegate?
    private var afterBreak: (() -> Void)?
    private var handledSong: MPMediaEntityPersistentID?
    private var monitor: Timer?
    private var observer: NSObjectProtocol?

    var breakTime: TimeInterval { breakPlayer?.currentTime ?? 0 }
    var breakDuration: TimeInterval { breakPlayer?.duration ?? 0 }
    /// Ferric must keep running in the background to catch song changes when the loaded tape has breaks.
    var needsBackground: Bool { currentTape.map { breaks.hasBreaks(in: $0.id) } ?? false }

    init() {
        player.beginGeneratingPlaybackNotifications()
        observer = NotificationCenter.default.addObserver(forName: .MPMusicPlayerControllerNowPlayingItemDidChange,
                                                          object: player, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.nowPlayingChanged() }
        }
        monitor = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.watchForSongEnd() }
        }
    }

    /// Just before a song ends, pause and play the break that belongs before the next song.
    private func watchForSongEnd() {
        guard breakNow == nil, let tape = currentTape, player.playbackState == .playing,
              player.shuffleMode == .off, let item = player.nowPlayingItem else { return }
        let remaining = item.playbackDuration - player.currentPlaybackTime
        guard remaining > 0, remaining < 0.45 else { return }
        let items = tape.playlist.items
        let index = player.indexOfNowPlayingItem
        guard index != NSNotFound, index + 1 < items.count else { return }
        let next = items[index + 1]
        guard next.persistentID != handledSong,
              let clip = breaks.breakBefore(song: next.persistentID, in: tape.id) else { return }
        handledSong = next.persistentID
        player.pause()
        playBreak(clip) { [weak self] in
            self?.player.skipToNextItem()
            self?.player.play()
        }
    }

    /// Fallback (shuffle, skips): a song with a break just started, so rewind it and play the break first.
    private func nowPlayingChanged() {
        // Winding past a song doesn't stop for its voice break; it plays if you press Play at its start.
        guard breakNow == nil, winding == 0, let tape = currentTape, let item = player.nowPlayingItem else { return }
        if item.persistentID == handledSong { return }
        guard let clip = breaks.breakBefore(song: item.persistentID, in: tape.id) else {
            handledSong = nil
            return
        }
        guard player.playbackState == .playing else { return }
        handledSong = item.persistentID
        player.pause()
        player.skipToBeginning()
        playBreak(clip) { [weak self] in self?.player.play() }
    }

    private func playBreak(_ clip: VoiceRecording, then: @escaping () -> Void) {
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let p = try AVAudioPlayer(contentsOf: breaks.url(for: clip))
            let d = BreakDelegate { [weak self] in Task { @MainActor in self?.breakEnded(resume: true) } }
            p.delegate = d
            breakDelegate = d
            breakPlayer = p
            afterBreak = then
            breakNow = clip
            p.play()
        } catch {
            then()
        }
    }

    private func breakEnded(resume: Bool) {
        breakPlayer?.stop()
        breakPlayer = nil
        breakDelegate = nil
        breakNow = nil
        let next = afterBreak
        afterBreak = nil
        if resume { next?() }
    }

    /// Skip the rest of the voice break and carry on with the music.
    func skipBreak() { breakEnded(resume: true) }

    func requestAccess() async {
        authStatus = await withCheckedContinuation { cont in
            MPMediaLibrary.requestAuthorization { cont.resume(returning: $0) }
        }
        if isAuthorized {
            loadPlaylists()
        } else {
            message = "Ferric needs access to your music. Turn on Media & Apple Music for Ferric in the Settings app."
        }
    }

    // MARK: Playlists

    func loadPlaylists() {
        guard isAuthorized else { return }
        busy = true; defer { busy = false }
        let found = (MPMediaQuery.playlists().collections as? [MPMediaPlaylist]) ?? []
        playlists = found
            .filter { $0.count > 0 }
            .map { p in
                let art = p.representativeItem?.artwork?.image(at: CGSize(width: 400, height: 400))
                return TapePlaylist(id: p.persistentID, name: p.name ?? "Untitled playlist", count: p.count, artwork: art, playlist: p)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if playlists.isEmpty {
            message = "No playlists found. Make or add one in the Music app, then try again."
        }
    }

    func play(_ tape: TapePlaylist) {
        if breakNow != nil { breakEnded(resume: false) }
        currentTape = tape
        handledSong = nil
        player.setQueue(with: tape.playlist)
        player.prepareToPlay { [weak self] error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.message = "Couldn't load that playlist: \(error.localizedDescription)"
                    return
                }
                // A break placed before the first song plays as an intro.
                if self.player.shuffleMode == .off, let first = tape.playlist.items.first,
                   let intro = self.breaks.breakBefore(song: first.persistentID, in: tape.id) {
                    self.handledSong = first.persistentID
                    self.playBreak(intro) { [weak self] in self?.player.play() }
                } else {
                    self.player.play()
                }
            }
        }
    }

    /// The song after the one playing now (or the first song), for placing a new break.
    var nextSongID: MPMediaEntityPersistentID? {
        guard let items = currentTape?.playlist.items, !items.isEmpty else { return nil }
        let i = player.indexOfNowPlayingItem
        if i != NSNotFound, i + 1 < items.count, player.nowPlayingItem != nil { return items[i + 1].persistentID }
        return items[0].persistentID
    }

    // MARK: Transport keys

    var hasTape: Bool { player.nowPlayingItem != nil }

    func play() async {
        if breakNow != nil { return }
        guard hasTape else { message = "Load a tape first: press Stop/Eject or tap the door."; return }
        endWinding()
        rampTask?.cancel()
        // Start in one clean step. The reels and motor sound still spool up on screen.
        guard spool && bendPitch else {
            player.play()
            if player.currentPlaybackRate > 0 && player.currentPlaybackRate != 1 { player.currentPlaybackRate = 1 }
            return
        }
        // Pitch bend: three gentle steps rather than many small ones, to keep stutter down.
        player.play()
        rampTask = Task { [player] in
            for rate: Float in [0.8, 0.92, 1] {
                if Task.isCancelled { return }
                player.currentPlaybackRate = rate
                try? await Task.sleep(nanoseconds: 150_000_000)
            }
        }
    }

    func stop() {
        if breakNow != nil { breakEnded(resume: false); player.pause(); return }
        if winding != 0 { endWinding(); return }
        rampTask?.cancel()
        guard spool && bendPitch, player.playbackState == .playing else { player.pause(); return }
        // Pitch bend: the motor drags the music down in three steps before it pauses.
        rampTask = Task { [player] in
            for rate: Float in [0.85, 0.65, 0.5] {
                if Task.isCancelled { return }
                player.currentPlaybackRate = rate
                try? await Task.sleep(nanoseconds: 120_000_000)
            }
            if !Task.isCancelled { player.pause() }
        }
    }

    /// Rew/FF latch like a real deck: press once to wind, the same key again (or Play or Stop) to release,
    /// or the other winding key to change direction. The music is quiet while winding, as on tape, and
    /// winding runs on into the next or previous song.
    func wind(forward: Bool) {
        if breakNow != nil { skipBreak() }
        guard hasTape else { message = "Load a tape first: press Stop/Eject or tap the door."; return }
        let dir = forward ? 1 : -1
        if winding == dir { endWinding(); return }
        rampTask?.cancel()
        if player.playbackState == .seekingForward || player.playbackState == .seekingBackward { player.endSeeking() }
        if player.playbackState == .playing { player.pause() }
        winding = dir
        windTimer?.invalidate()
        windTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.windStep() }
        }
    }

    private func windStep() {
        guard winding != 0, let item = player.nowPlayingItem else { endWinding(); return }
        let step = 1.4 * Double(winding)              // about 14× speed
        let duration = item.playbackDuration
        let t = player.currentPlaybackTime.isFinite ? player.currentPlaybackTime : 0
        let next = t + step
        if winding > 0 && duration > 0 && next >= duration - 0.5 {
            // Wind on into the next song.
            player.skipToNextItem()
            if player.nowPlayingItem == nil { endWinding() }
        } else if winding < 0 && next <= 0 {
            if t <= 0.5 {
                // Already at the start: wind back into the end of the song before.
                let before = player.nowPlayingItem?.persistentID
                player.skipToPreviousItem()
                if let d = player.nowPlayingItem?.playbackDuration, player.nowPlayingItem?.persistentID != before, d > 2 {
                    player.currentPlaybackTime = d - 1
                } else {
                    player.currentPlaybackTime = 0
                    endWinding()
                }
            } else {
                player.currentPlaybackTime = 0
            }
        } else {
            player.currentPlaybackTime = next
        }
    }

    private func endWinding() {
        windTimer?.invalidate()
        windTimer = nil
        winding = 0
    }

    /// A jolt: the tape wobbles. Apple Music audio can't be processed by apps, so the warble comes from
    /// nudging the Music app's playback speed for a moment.
    func wobble(strength: Double) {
        guard wobbleOnShake, breakNow == nil, winding == 0, player.playbackState == .playing,
              Date().timeIntervalSince(lastWobble) > 0.8 else { return }
        lastWobble = Date()
        rampTask?.cancel()
        let depth = Float(min(1, strength) * 0.12)
        rampTask = Task { [player] in
            for rate: Float in [1 - depth, 1 + depth * 0.5, 1] {
                if Task.isCancelled { return }
                player.currentPlaybackRate = rate
                try? await Task.sleep(nanoseconds: 110_000_000)
            }
        }
    }

    func next() async {
        if breakNow != nil { skipBreak(); return }
        player.skipToNextItem()
    }

    func previous() async {
        if player.currentPlaybackTime > 3 { player.skipToBeginning() } else { player.skipToPreviousItem() }
    }

}

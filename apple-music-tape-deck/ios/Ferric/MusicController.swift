import Foundation
import MediaPlayer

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
    private var rampTask: Task<Void, Never>?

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
                let art = p.representativeItem?.artwork?.image(at: CGSize(width: 88, height: 88))
                return TapePlaylist(id: p.persistentID, name: p.name ?? "Untitled playlist", count: p.count, artwork: art, playlist: p)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if playlists.isEmpty {
            message = "No playlists found. Make or add one in the Music app, then try again."
        }
    }

    func play(_ tape: TapePlaylist) {
        player.setQueue(with: tape.playlist)
        player.prepareToPlay { [weak self] error in
            Task { @MainActor in
                if let error {
                    self?.message = "Couldn't load that playlist: \(error.localizedDescription)"
                } else {
                    self?.player.play()
                }
            }
        }
    }

    // MARK: Transport keys

    var hasTape: Bool { player.nowPlayingItem != nil }

    func play() async {
        guard hasTape else { message = "Load a tape first: press Stop/Eject or tap the door."; return }
        if isSeeking { player.endSeeking() }
        rampTask?.cancel()
        player.play()
        guard spool else { player.currentPlaybackRate = 1; return }
        // Spool up: start slow and ease up to normal speed over about half a second.
        rampTask = Task { [player] in
            let steps = 10
            for i in 0...steps {
                if Task.isCancelled { return }
                let p = Float(i) / Float(steps)
                player.currentPlaybackRate = 0.5 + 0.5 * (1 - (1 - p) * (1 - p))
                try? await Task.sleep(nanoseconds: 45_000_000)
            }
            player.currentPlaybackRate = 1
        }
    }

    func stop() {
        if isSeeking { player.endSeeking() }
        rampTask?.cancel()
        guard spool, player.playbackState == .playing else { player.pause(); return }
        // Slow down: the motor coasts to a stop before the music pauses.
        rampTask = Task { [player] in
            let steps = 10
            for i in 0...steps {
                if Task.isCancelled { return }
                let p = Float(i) / Float(steps)
                player.currentPlaybackRate = max(0.25, 1 - 0.75 * p * p)
                try? await Task.sleep(nanoseconds: 45_000_000)
            }
            if !Task.isCancelled { player.pause() }
        }
    }

    /// Rew/FF latch like a real deck: press once to wind, again (or Play/Stop) to release.
    func wind(forward: Bool) {
        let state = player.playbackState
        if (forward && state == .seekingForward) || (!forward && state == .seekingBackward) {
            player.endSeeking()
            return
        }
        if isSeeking { player.endSeeking() }
        forward ? player.beginSeekingForward() : player.beginSeekingBackward()
    }

    func next() async { player.skipToNextItem() }

    func previous() async {
        if player.currentPlaybackTime > 3 { player.skipToBeginning() } else { player.skipToPreviousItem() }
    }

    private var isSeeking: Bool {
        player.playbackState == .seekingForward || player.playbackState == .seekingBackward
    }
}

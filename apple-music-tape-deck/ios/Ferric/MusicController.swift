import Foundation
import MusicKit

/// Talks to Apple Music: access, subscription, search, library playlists and the transport.
@MainActor
final class MusicController: ObservableObject {
    @Published var authStatus: MusicAuthorization.Status = MusicAuthorization.currentStatus
    @Published var canPlayCatalog = false
    @Published var canOfferSubscription = false
    @Published var searchResults: MusicItemCollection<Song> = []
    @Published var playlists: MusicItemCollection<Playlist> = []
    @Published var message: String?
    @Published var busy = false

    let player = ApplicationMusicPlayer.shared
    private var subscriptionTask: Task<Void, Never>?

    init() {
        if authStatus == .authorized { watchSubscription() }
    }

    func requestAccess() async {
        authStatus = await MusicAuthorization.request()
        if authStatus == .authorized {
            watchSubscription()
        } else {
            message = "Ferric needs access to Apple Music. You can allow it in Settings › Ferric."
        }
    }

    private func watchSubscription() {
        subscriptionTask?.cancel()
        subscriptionTask = Task { [weak self] in
            for await sub in MusicSubscription.subscriptionUpdates {
                self?.canPlayCatalog = sub.canPlayCatalogContent
                self?.canOfferSubscription = sub.canBecomeSubscriber
            }
        }
    }

    // MARK: Browsing

    func search(_ term: String) async {
        let term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { searchResults = []; return }
        busy = true; defer { busy = false }
        do {
            var request = MusicCatalogSearchRequest(term: term, types: [Song.self])
            request.limit = 25
            searchResults = try await request.response().songs
        } catch {
            message = "Search failed: \(error.localizedDescription)"
        }
    }

    func loadPlaylists() async {
        busy = true; defer { busy = false }
        do {
            let request = MusicLibraryRequest<Playlist>()
            playlists = try await request.response().items
        } catch {
            message = "Couldn't read your playlists: \(error.localizedDescription)"
        }
    }

    // MARK: Loading tapes

    func play(songs: MusicItemCollection<Song>, startingAt song: Song) async {
        player.queue = ApplicationMusicPlayer.Queue(for: songs, startingAt: song)
        await start()
    }

    func play(playlist: Playlist) async {
        busy = true; defer { busy = false }
        do {
            let detailed = try await playlist.with([.tracks])
            guard let tracks = detailed.tracks, !tracks.isEmpty else {
                message = "That playlist is empty."
                return
            }
            player.queue = ApplicationMusicPlayer.Queue(for: tracks, startingAt: nil)
            await start()
        } catch {
            message = "Couldn't open that playlist: \(error.localizedDescription)"
        }
    }

    private func start() async {
        do {
            try await player.prepareToPlay()
            try await player.play()
        } catch {
            message = "Playback failed: \(error.localizedDescription)"
        }
    }

    // MARK: Transport keys

    var hasTape: Bool { player.queue.currentEntry != nil }

    func play() async {
        guard hasTape else { message = "Load a tape first: press Eject."; return }
        if isSeeking { player.endSeeking() }
        do { try await player.play() } catch { message = "Playback failed: \(error.localizedDescription)" }
    }

    func stop() {
        if isSeeking { player.endSeeking() }
        player.pause()
    }

    /// Rew/FF latch like a real deck: press once to wind, again (or Play/Stop) to release.
    func wind(forward: Bool) {
        let status = player.state.playbackStatus
        if (forward && status == .seekingForward) || (!forward && status == .seekingBackward) {
            player.endSeeking()
            return
        }
        if isSeeking { player.endSeeking() }
        forward ? player.beginSeekingForward() : player.beginSeekingBackward()
    }

    func next() async {
        do { try await player.skipToNextEntry() } catch { message = "Nothing after this track." }
    }

    func previous() async {
        if player.playbackTime > 3 { player.restartCurrentEntry(); return }
        do { try await player.skipToPreviousEntry() } catch { player.restartCurrentEntry() }
    }

    private var isSeeking: Bool {
        let s = player.state.playbackStatus
        return s == .seekingForward || s == .seekingBackward
    }
}

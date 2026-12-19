import SwiftUI
import MusicKit

/// The "tape shelf": search the catalogue or pick one of your library playlists.
struct LibraryView: View {
    @EnvironmentObject private var music: MusicController
    @Environment(\.dismiss) private var dismiss
    @State private var shelf = Shelf.search
    @State private var term = ""

    enum Shelf: String, CaseIterable { case search = "Search", playlists = "Playlists" }

    var body: some View {
        NavigationStack {
            List {
                Picker("Shelf", selection: $shelf) {
                    ForEach(Shelf.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)

                switch shelf {
                case .search: searchRows
                case .playlists: playlistRows
                }
            }
            .overlay { if music.busy { ProgressView() } }
            .navigationTitle("Load a tape")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .searchable(text: $term, prompt: "Songs, artists, albums")
            .onSubmit(of: .search) { shelf = .search; Task { await music.search(term) } }
            .task(id: shelf) { if shelf == .playlists && music.playlists.isEmpty { await music.loadPlaylists() } }
        }
        .tint(.ferricAccent)
    }

    @ViewBuilder private var searchRows: some View {
        if music.searchResults.isEmpty {
            Text("Search for something to spool onto the tape.").foregroundColor(.secondary)
        }
        ForEach(music.searchResults) { song in
            Button {
                Task { await music.play(songs: music.searchResults, startingAt: song); dismiss() }
            } label: {
                row(title: song.title, subtitle: song.artistName, artwork: song.artwork)
            }
        }
    }

    @ViewBuilder private var playlistRows: some View {
        if music.playlists.isEmpty && !music.busy {
            Text("No playlists in your library.").foregroundColor(.secondary)
        }
        ForEach(music.playlists) { playlist in
            Button {
                Task { await music.play(playlist: playlist); dismiss() }
            } label: {
                row(title: playlist.name, subtitle: playlist.curatorName ?? "", artwork: playlist.artwork)
            }
        }
    }

    private func row(title: String, subtitle: String, artwork: Artwork?) -> some View {
        HStack(spacing: 12) {
            Group {
                if let artwork {
                    ArtworkImage(artwork, width: 44, height: 44)
                } else {
                    Image(systemName: "recordingtape").frame(width: 44, height: 44)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundColor(.primary).lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
                }
            }
        }
    }
}

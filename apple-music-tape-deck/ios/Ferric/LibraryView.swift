import SwiftUI

/// The tape shelf: the playlists in your music library.
struct LibraryView: View {
    @EnvironmentObject private var music: MusicController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if music.playlists.isEmpty && !music.busy {
                    Text("No playlists yet. Make or add one in the Music app, then pull down to refresh.")
                        .foregroundColor(.secondary)
                }
                ForEach(music.playlists) { tape in
                    Button {
                        music.play(tape)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Group {
                                if let art = tape.artwork {
                                    Image(uiImage: art).resizable().scaledToFill()
                                } else {
                                    Image(systemName: "recordingtape").foregroundColor(.secondary)
                                }
                            }
                            .frame(width: 44, height: 44)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(tape.name).foregroundColor(.primary).lineLimit(1)
                                Text("\(tape.count) song\(tape.count == 1 ? "" : "s")")
                                    .font(.subheadline).foregroundColor(.secondary)
                            }
                        }
                    }
                }
            }
            .refreshable { await music.loadPlaylists() }
            .overlay { if music.busy { ProgressView() } }
            .navigationTitle("Your playlists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .onAppear { if music.playlists.isEmpty { music.loadPlaylists() } }
        }
        .tint(Color.ferricAccent)
    }
}

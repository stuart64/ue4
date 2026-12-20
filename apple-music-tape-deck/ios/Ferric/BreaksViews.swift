import SwiftUI
import MediaPlayer

// MARK: - Recorder

/// Record a voice break of up to 30 seconds, name it, and choose the song it plays before.
struct RecorderView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var store: VoiceBreakStore
    @Environment(\.dismiss) private var dismiss
    /// Preselected song to play the break before (from the Voice breaks list).
    var placeBefore: MPMediaEntityPersistentID?

    @StateObject private var rec = VoiceRecorder()
    @StateObject private var preview = ClipPlayer()
    @State private var name = ""
    @State private var target: MPMediaEntityPersistentID = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    dial
                    LevelBar(level: rec.level)
                        .frame(height: 6)
                        .padding(.horizontal, 40)
                    mainButton
                    if rec.take != nil && !rec.isRecording { details }
                    if rec.permissionDenied {
                        Text("Ferric can't use the microphone. Turn it on in Settings › Apps › Ferric.")
                            .font(.footnote)
                            .foregroundColor(Color(hex: 0xFFB36B))
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(20)
            }
            .background(Color.ferricGround.ignoresSafeArea())
            .navigationTitle("Record a voice break")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { preview.stop(); rec.discard(); dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(rec.take == nil || rec.isRecording)
                }
            }
            .onAppear {
                target = placeBefore ?? music.nextSongID ?? 0
            }
        }
        .tint(PocketArt.copper)
    }

    private var dial: some View {
        let shown = rec.isRecording ? rec.elapsed : rec.takeDuration
        return ZStack {
            Circle().stroke(Color(hex: 0x3A3532), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(1, shown / VoiceRecorder.maxLength))
                .stroke(rec.isRecording ? Color(hex: 0xE5483A) : PocketArt.copper, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                Text(PocketArt.clock(shown))
                    .font(.system(size: 44, weight: .semibold).monospacedDigit())
                    .foregroundColor(PocketArt.text)
                Text(rec.isRecording ? "Recording · up to 0:30" : (rec.take == nil ? "Up to 30 seconds" : "Your take"))
                    .font(.system(size: 13))
                    .foregroundColor(PocketArt.textFaint)
            }
        }
        .frame(width: 210, height: 210)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var mainButton: some View {
        if rec.isRecording {
            Button { rec.stop() } label: {
                RoundedRectangle(cornerRadius: 8).fill(Color.white).frame(width: 30, height: 30)
                    .frame(width: 78, height: 78)
                    .background(Circle().fill(Color(hex: 0xE5483A)))
            }
            .accessibilityLabel("Stop recording")
        } else if let take = rec.take {
            HStack(spacing: 14) {
                Button { preview.toggle(take) } label: {
                    Label(preview.playing == take ? "Stop" : "Play back", systemImage: preview.playing == take ? "stop.fill" : "play.fill")
                        .frame(minWidth: 130, minHeight: 48)
                }
                .buttonStyle(.bordered)
                Button {
                    preview.stop()
                    Task { await rec.start() }
                } label: {
                    Label("Record again", systemImage: "arrow.counterclockwise")
                        .frame(minWidth: 130, minHeight: 48)
                }
                .buttonStyle(.bordered)
            }
        } else {
            Button {
                if music.player.playbackState == .playing { music.player.pause() }
                Task { await rec.start() }
            } label: {
                Circle().fill(Color(hex: 0xE5483A)).frame(width: 64, height: 64)
                    .padding(7)
                    .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 3))
            }
            .accessibilityLabel("Start recording")
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField("Name (for example: Intro, For Sam)", text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 16))
            if let tape = music.currentTape {
                Picker("Play before", selection: $target) {
                    Text("Don't place it yet").tag(MPMediaEntityPersistentID(0))
                    ForEach(tape.playlist.items, id: \.persistentID) { item in
                        Text(item.title ?? "Untitled").tag(item.persistentID)
                    }
                }
                .pickerStyle(.menu)
                Text("Plays on \(tape.name), just before that song.")
                    .font(.footnote)
                    .foregroundColor(PocketArt.textFaint)
            } else {
                Text("Load a playlist to choose where this plays. It's saved in Voice breaks either way.")
                    .font(.footnote)
                    .foregroundColor(PocketArt.textFaint)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func save() {
        guard let take = rec.take else { return }
        preview.stop()
        let clip = store.add(fileURL: take, duration: rec.takeDuration, name: name)
        rec.keep()
        if let tape = music.currentTape, target != 0 {
            store.place(clip, before: target, in: tape.id)
        }
        dismiss()
    }
}

private struct LevelBar: View {
    let level: Float
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x3A3532))
                Capsule().fill(PocketArt.copper).frame(width: g.size.width * CGFloat(level))
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Voice breaks list

/// Where breaks play on the current playlist, plus all recordings.
struct BreaksView: View {
    @EnvironmentObject private var music: MusicController
    @EnvironmentObject private var store: VoiceBreakStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var preview = ClipPlayer()
    @State private var recordFor: RecordTarget?

    struct RecordTarget: Identifiable { let id = UUID(); let song: MPMediaEntityPersistentID? }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { recordFor = RecordTarget(song: nil) } label: {
                        Label("Record a voice break", systemImage: "mic.fill")
                    }
                }

                if let tape = music.currentTape {
                    Section {
                        ForEach(Array(tape.playlist.items.enumerated()), id: \.offset) { i, item in
                            if let clip = store.breakBefore(song: item.persistentID, in: tape.id) {
                                breakRow(clip, song: item, tape: tape)
                            }
                            songRow(i, item, tape: tape)
                        }
                    } header: {
                        Text("On \(tape.name)")
                    } footer: {
                        Text("A voice break plays just before the song under it. Use the microphone button on a song to add one.")
                    }
                } else {
                    Section {
                        Text("Load a playlist to place voice breaks between its songs.")
                            .foregroundColor(.secondary)
                    }
                }

                Section("Your recordings") {
                    if store.recordings.isEmpty {
                        Text("No recordings yet.").foregroundColor(.secondary)
                    }
                    ForEach(store.recordings) { clip in
                        HStack(spacing: 12) {
                            playButton(clip)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(clip.name).lineLimit(1)
                                Text(PocketArt.clock(clip.duration)).font(.footnote.monospacedDigit()).foregroundColor(.secondary)
                            }
                        }
                        .swipeActions {
                            Button(role: .destructive) { preview.stop(); store.delete(clip) } label: { Label("Delete", systemImage: "trash") }
                        }
                    }
                }
            }
            .navigationTitle("Voice breaks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { preview.stop(); dismiss() } }
            }
            .sheet(item: $recordFor) { t in
                RecorderView(placeBefore: t.song)
                    .environmentObject(music)
                    .environmentObject(store)
            }
        }
        .tint(PocketArt.copper)
    }

    private func songRow(_ i: Int, _ item: MPMediaItem, tape: TapePlaylist) -> some View {
        HStack(spacing: 12) {
            Text(String(format: "%02d", i + 1))
                .font(.footnote.monospacedDigit())
                .foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title ?? "Untitled").lineLimit(1)
                if let artist = item.artist { Text(artist).font(.footnote).foregroundColor(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            Menu {
                Section("Play a break before this song") {
                    Button { recordFor = RecordTarget(song: item.persistentID) } label: {
                        Label("Record new…", systemImage: "mic.fill")
                    }
                    ForEach(store.recordings) { clip in
                        Button(clip.name) { store.place(clip, before: item.persistentID, in: tape.id) }
                    }
                }
            } label: {
                Image(systemName: "mic.badge.plus")
                    .font(.system(size: 18))
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Add a voice break before \(item.title ?? "this song")")
        }
    }

    private func breakRow(_ clip: VoiceRecording, song: MPMediaItem, tape: TapePlaylist) -> some View {
        HStack(spacing: 12) {
            playButton(clip)
            VStack(alignment: .leading, spacing: 1) {
                Text("Voice break: \(clip.name)").foregroundColor(PocketArt.copper).lineLimit(1)
                Text(PocketArt.clock(clip.duration)).font(.footnote.monospacedDigit()).foregroundColor(.secondary)
            }
        }
        .swipeActions {
            Button(role: .destructive) { store.place(nil, before: song.persistentID, in: tape.id) } label: {
                Label("Remove", systemImage: "minus.circle")
            }
        }
    }

    private func playButton(_ clip: VoiceRecording) -> some View {
        let url = store.url(for: clip)
        return Button { preview.toggle(url) } label: {
            Image(systemName: preview.playing == url ? "stop.circle.fill" : "play.circle.fill")
                .font(.system(size: 26))
                .foregroundColor(PocketArt.copper)
        }
        .buttonStyle(.plain)
        .frame(width: 44, height: 44)
        .accessibilityLabel(preview.playing == url ? "Stop \(clip.name)" : "Play \(clip.name)")
    }
}

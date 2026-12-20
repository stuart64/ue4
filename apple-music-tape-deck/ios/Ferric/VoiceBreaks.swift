import Foundation
import AVFoundation
import MediaPlayer

/// A voice clip the user recorded (up to 30 seconds).
struct VoiceRecording: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    let created: Date
    var duration: TimeInterval
    var fileName: String
}

/// Keeps the recordings and where they play: before a given song in a given playlist.
@MainActor
final class VoiceBreakStore: ObservableObject {
    @Published private(set) var recordings: [VoiceRecording] = []
    /// playlist id → (song id → recording id). Ids are the library's persistent ids as strings.
    @Published private(set) var placements: [String: [String: UUID]] = [:]

    private struct Saved: Codable {
        var recordings: [VoiceRecording]
        var placements: [String: [String: UUID]]
    }

    static let folder: URL = {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("VoiceBreaks", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()
    private var indexURL: URL { Self.folder.appendingPathComponent("breaks.json") }

    init() { load() }

    func url(for r: VoiceRecording) -> URL { Self.folder.appendingPathComponent(r.fileName) }

    @discardableResult
    func add(fileURL: URL, duration: TimeInterval, name: String) -> VoiceRecording {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let r = VoiceRecording(id: UUID(),
                               name: trimmed.isEmpty ? "Voice break \(recordings.count + 1)" : trimmed,
                               created: Date(), duration: duration, fileName: fileURL.lastPathComponent)
        recordings.insert(r, at: 0)
        save()
        return r
    }

    func delete(_ r: VoiceRecording) {
        try? FileManager.default.removeItem(at: url(for: r))
        recordings.removeAll { $0.id == r.id }
        for key in placements.keys {
            placements[key] = placements[key]?.filter { $0.value != r.id }
        }
        save()
    }

    func breakBefore(song: MPMediaEntityPersistentID, in playlist: MPMediaEntityPersistentID) -> VoiceRecording? {
        guard let id = placements[String(playlist)]?[String(song)] else { return nil }
        return recordings.first { $0.id == id }
    }

    /// Place a recording before a song; pass nil to remove the break there.
    func place(_ r: VoiceRecording?, before song: MPMediaEntityPersistentID, in playlist: MPMediaEntityPersistentID) {
        var map = placements[String(playlist)] ?? [:]
        map[String(song)] = r?.id
        placements[String(playlist)] = map.isEmpty ? nil : map
        save()
    }

    func hasBreaks(in playlist: MPMediaEntityPersistentID) -> Bool {
        !(placements[String(playlist)]?.isEmpty ?? true)
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return }
        // Drop entries whose audio file has gone missing.
        recordings = saved.recordings.filter { FileManager.default.fileExists(atPath: url(for: $0).path) }
        let ids = Set(recordings.map(\.id))
        placements = saved.placements.mapValues { $0.filter { ids.contains($0.value) } }.filter { !$0.value.isEmpty }
    }

    private func save() {
        let saved = Saved(recordings: recordings, placements: placements)
        if let data = try? JSONEncoder().encode(saved) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}

// MARK: - Recorder

/// Records one voice clip of up to 30 seconds into the VoiceBreaks folder.
@MainActor
final class VoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    static let maxLength: TimeInterval = 30

    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var level: Float = 0
    @Published private(set) var take: URL?
    @Published private(set) var takeDuration: TimeInterval = 0
    @Published private(set) var permissionDenied = false

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var kept = false

    func start() async {
        let granted = await withCheckedContinuation { cont in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
        guard granted else { permissionDenied = true; return }
        discard()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
            try session.setActive(true)
            let url = VoiceBreakStore.folder.appendingPathComponent(UUID().uuidString + ".m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ]
            let r = try AVAudioRecorder(url: url, settings: settings)
            r.delegate = self
            r.isMeteringEnabled = true
            guard r.record(forDuration: Self.maxLength) else { restoreSession(); return }
            recorder = r
            take = url
            kept = false
            elapsed = 0
            isRecording = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch {
            restoreSession()
        }
    }

    func stop() { recorder?.stop() }

    /// Throw away the current take (unless it was saved).
    func discard() {
        if isRecording { recorder?.stop() }
        if let take, !kept { try? FileManager.default.removeItem(at: take) }
        take = nil
        takeDuration = 0
        elapsed = 0
    }

    /// Mark the take as saved, so discard() won't delete it.
    func keep() { kept = true }

    private func tick() {
        guard let r = recorder, r.isRecording else { return }
        r.updateMeters()
        elapsed = r.currentTime
        level = max(0, min(1, (r.averagePower(forChannel: 0) + 50) / 50))
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in self.finish(ok: flag) }
    }

    private func finish(ok: Bool) {
        timer?.invalidate()
        timer = nil
        isRecording = false
        level = 0
        recorder = nil
        if ok, let take, let player = try? AVAudioPlayer(contentsOf: take), player.duration > 0.3 {
            takeDuration = player.duration
        } else {
            if let take { try? FileManager.default.removeItem(at: take) }
            take = nil
        }
        restoreSession()
    }

    private func restoreSession() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
    }
}

// MARK: - Clip preview

/// Plays a recording for preview in the recorder and the breaks list.
@MainActor
final class ClipPlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var playing: URL?
    private var player: AVAudioPlayer?

    func toggle(_ url: URL) {
        if playing == url { stop(); return }
        stop()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        guard let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.delegate = self
        p.play()
        player = p
        playing = url
    }

    func stop() {
        player?.stop()
        player = nil
        playing = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
}

/// Tells the music controller when a voice break has finished.
final class BreakDelegate: NSObject, AVAudioPlayerDelegate {
    private let done: () -> Void
    init(done: @escaping () -> Void) { self.done = done }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { done() }
    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { done() }
}

import AppKit
import AVFoundation

struct RoomTrack: Codable, Equatable {
    let path: String
    let title: String
    var artist: String? = nil
    let duration: TimeInterval
}

final class RoomMusicPlayer: NSObject, AVAudioPlayerDelegate {
    private(set) var tracks: [RoomTrack] = []
    private(set) var currentPath: String?
    private(set) var message: String?
    var onChange: (() -> Void)?
    var onPlaybackChange: (() -> Void)?
    private var audio: AVAudioPlayer?
    private let manifest: URL
    private let importQueue = DispatchQueue(label: "local.desktoplivingroom.music-library", qos: .userInitiated)

    var currentTrack: RoomTrack? { tracks.first { $0.path == currentPath } }
    var isPlaying: Bool { audio?.isPlaying == true }
    var currentTime: TimeInterval { audio?.currentTime ?? 0 }
    var duration: TimeInterval { audio?.duration ?? currentTrack?.duration ?? 0 }

    init(directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("DesktopLivingRoom"), bundledDirectory: URL? = Bundle.main.resourceURL?
        .appendingPathComponent("Assets/Music")) {
        manifest = directory.appendingPathComponent("music-library.json")
        super.init()
        do {
            if FileManager.default.fileExists(atPath: manifest.path) {
                tracks = try JSONDecoder().decode([RoomTrack].self, from: Data(contentsOf: manifest))
            }
            if let bundledDirectory, FileManager.default.fileExists(atPath: bundledDirectory.path) {
                let urls = try FileManager.default.contentsOfDirectory(at: bundledDirectory,
                    includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]).sorted { $0.lastPathComponent < $1.lastPathComponent }
                for url in urls where !tracks.contains(where: { $0.path == url.path }) {
                    if let track = try? Self.track(at: url) { tracks.append(track) }
                }
            }
        } catch {
            message = "歌单读取失败，请重新添加音乐。"
        }
        currentPath = tracks.first?.path
    }

    func add(_ urls: [URL], completion: @escaping (String?) -> Void) {
        importQueue.async {
            var imported: [RoomTrack] = []
            var failed = 0
            for url in urls {
                do { imported.append(try Self.track(at: url.standardizedFileURL)) }
                catch { failed += 1 }
            }
            DispatchQueue.main.async {
                var proposed = self.tracks
                var latestAddedPath: String?
                for track in imported where !proposed.contains(where: { $0.path == track.path }) {
                    proposed.append(track)
                    latestAddedPath = track.path
                }
                do {
                    try FileManager.default.createDirectory(at: self.manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try JSONEncoder().encode(proposed).write(to: self.manifest, options: .atomic)
                    self.tracks = proposed
                    if self.currentPath == nil { self.currentPath = self.tracks.first?.path }
                    self.message = failed == 0 ? nil : "\(failed) 个文件无法解码，请使用 MP3、M4A 或 WAV。"
                } catch {
                    self.message = "歌单保存失败：\(error.localizedDescription)"
                    self.onChange?()
                    completion(nil)
                    return
                }
                self.onChange?()
                completion(latestAddedPath)
            }
        }
    }

    private static func track(at url: URL) throws -> RoomTrack {
        let player = try AVAudioPlayer(contentsOf: url)
        let filename = url.deletingPathExtension().lastPathComponent
        let components = filename.components(separatedBy: " - ")
        let title = components.count > 1 ? components.dropFirst().joined(separator: " - ") : filename
        let artist = components.count > 1 ? components.first : nil
        return RoomTrack(path: url.path, title: title, artist: artist, duration: player.duration)
    }

    @discardableResult func play(path: String? = nil) -> Bool {
        guard let path = path ?? currentPath ?? tracks.first?.path,
              tracks.contains(where: { $0.path == path }) else { return false }
        do {
            if path == currentPath, let audio {
                guard audio.play() else { throw CocoaError(.fileReadUnknown) }
            } else {
                let next = try AVAudioPlayer(contentsOf: URL(fileURLWithPath: path))
                next.delegate = self
                next.volume = 0.38
                next.prepareToPlay()
                guard next.play() else { throw CocoaError(.fileReadUnknown) }
                audio?.stop()
                audio = next
                currentPath = path
            }
            message = nil
            onPlaybackChange?()
            onChange?()
            return true
        } catch {
            // A failed selection leaves the current, working track intact.
            message = "无法播放这首音乐，请检查原文件是否存在且可以读取。"
            onChange?()
            return false
        }
    }

    func pause() {
        audio?.pause()
        onPlaybackChange?()
        onChange?()
    }

    func step(_ offset: Int) {
        guard !tracks.isEmpty else { return }
        let index = tracks.firstIndex { $0.path == currentPath } ?? 0
        let next = (index + offset % tracks.count + tracks.count) % tracks.count
        play(path: tracks[next].path)
    }

    func seek(to fraction: Double) {
        guard let audio, fraction.isFinite else { return }
        audio.currentTime = min(max(fraction, 0), 1) * audio.duration
        onChange?()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        guard player === audio else { return }
        if flag, let index = tracks.firstIndex(where: { $0.path == currentPath }), index + 1 < tracks.count {
            play(path: tracks[index + 1].path)
        } else {
            audio?.currentTime = 0
            if !flag { message = "音乐解码中断，请重新选择曲目。" }
            onPlaybackChange?()
            onChange?()
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        guard player === audio else { return }
        audio?.stop()
        message = "音乐解码失败，请选择其他文件。"
        onPlaybackChange?()
        onChange?()
    }
}

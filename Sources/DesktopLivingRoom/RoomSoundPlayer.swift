import AppKit
import AVFoundation

final class RoomSoundPlayer {
    enum Effect: String, CaseIterable {
        case lampOn = "lamp-on"
        case lampOff = "lamp-off"
        case fireOn = "fire-on"
        case fireOff = "fire-off"
        case shelfPlaced = "shelf-placed"
        case shelfRemoved = "shelf-removed"
        case photoPlaced = "photo-placed"
        case photoRemoved = "photo-removed"
        case trashDrop = "trash-drop"
        case teaBag = "tea-bag"
        case teaPour = "tea-pour"
        case teaReady = "tea-ready"
        case matchStrike = "match-strike"
        case catMeow = "cat-meow"
    }

    private var sounds: [Effect: AVAudioPlayer] = [:]

    func load(from directory: URL) {
        for effect in Effect.allCases {
            let extensionName = effect == .shelfPlaced || effect == .shelfRemoved ||
                effect == .photoPlaced || effect == .photoRemoved ? "aiff" : "wav"
            let url = directory.appendingPathComponent(effect.rawValue).appendingPathExtension(extensionName)
            guard let sound = try? AVAudioPlayer(contentsOf: url) else { continue }
            sound.volume = 0.92
            sound.prepareToPlay()
            sounds[effect] = sound
        }
    }

    func play(_ effect: Effect) {
        let related: [Effect]
        switch effect {
        case .lampOn, .lampOff: related = [.lampOn, .lampOff]
        case .fireOn, .fireOff: related = [.fireOn, .fireOff]
        case .shelfPlaced, .shelfRemoved: related = [.shelfPlaced, .shelfRemoved]
        case .photoPlaced, .photoRemoved: related = [.photoPlaced, .photoRemoved]
        case .trashDrop: related = [.trashDrop]
        case .teaBag, .teaPour, .teaReady: related = [.teaBag, .teaPour, .teaReady]
        case .matchStrike: related = [.matchStrike]
        case .catMeow: related = [.catMeow]
        }
        for previous in related { sounds[previous]?.stop() }
        guard let sound = sounds[effect] else { return }
        sound.currentTime = 0
        sound.play()
    }
}

import AppKit

final class RoomSoundPlayer {
    enum Effect: String, CaseIterable {
        case lampOn = "lamp-on"
        case lampOff = "lamp-off"
        case fireOn = "fire-on"
        case fireOff = "fire-off"
    }

    private var sounds: [Effect: NSSound] = [:]

    func load(from directory: URL) {
        for effect in Effect.allCases {
            let url = directory.appendingPathComponent(effect.rawValue).appendingPathExtension("wav")
            guard let sound = NSSound(contentsOf: url, byReference: false) else { continue }
            sound.volume = 0.65
            sounds[effect] = sound
        }
    }

    func play(_ effect: Effect) {
        let related: [Effect]
        switch effect {
        case .lampOn, .lampOff: related = [.lampOn, .lampOff]
        case .fireOn, .fireOff: related = [.fireOn, .fireOff]
        }
        for previous in related { sounds[previous]?.stop() }
        sounds[effect]?.play()
    }
}

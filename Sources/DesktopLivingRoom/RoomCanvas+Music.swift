import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

extension RoomCanvas {
    func updateRecordPlayback() {
        recordAnimation.update(playing: localMusic.isPlaying || netEaseIsPlaying,
                               visible: window?.isVisible == true && !NSApp.isHidden)
    }

    func refreshRecordPlayback() {
        updateRecordPlayback()
        guard window?.isVisible == true, !NSApp.isHidden,
              !localMusic.isPlaying, !readingRecordPlayback else { return }
        readingRecordPlayback = true
        recordMusicClient.read { [weak self] snapshot in
            guard let self else { return }
            self.readingRecordPlayback = false
            self.netEaseIsPlaying = !self.localMusic.isPlaying && snapshot.isPlaying == true
            self.updateRecordPlayback()
        }
    }

    func toggleMusicCard() {
        if musicCard != nil {
            closeMusicCard()
            return
        }
        let card = MusicCard(player: localMusic)
        let size = NSSize(width: 380, height: 460)
        card.frame = NSRect(x: min(max(recordBounds.maxX + 12, 12), bounds.width - size.width - 12),
                            y: min(max(recordBounds.minY, 12), bounds.height - size.height - 12),
                            width: size.width, height: size.height)
        card.onClose = { [weak self] in self?.closeMusicCard() }
        card.onHeightChange = { [weak self, weak card] height in
            guard let self, let card else { return }
            var frame = card.frame
            frame.size.height = min(height, self.bounds.height - 24)
            frame.origin.y = min(max(self.recordBounds.minY, 12), self.bounds.height - frame.height - 12)
            card.frame = frame
        }
        addSubview(card)
        musicCard = card
        card.start()
        musicOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.closeMusicCard()
        }
    }

    func closeMusicCard() {
        musicCard?.stop()
        musicCard?.removeFromSuperview()
        musicCard = nil
        if let musicOutsideMonitor { NSEvent.removeMonitor(musicOutsideMonitor) }
        musicOutsideMonitor = nil
    }

}

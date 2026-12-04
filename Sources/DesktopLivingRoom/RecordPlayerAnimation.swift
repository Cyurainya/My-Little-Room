import AppKit
import ImageIO

final class RecordPlayerAnimation {
    var onFrameChange: (() -> Void)?
    private var frames: [NSImage] = []
    private var timer: Timer?
    private var frameIndex = 0
    private var playing = false
    private var visible = false
    private var frameStartedAt: TimeInterval = 0

    init() {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(motionPreferenceChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
    }

    deinit {
        timer?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    func load(from url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        let width = sheet.width / 8
        let height = sheet.height / 6
        frames = (0..<48).compactMap { index in
            guard let image = sheet.cropping(to: CGRect(
                x: index % 8 * width, y: index / 8 * height, width: width, height: height
            )) else { return nil }
            return NSImage(cgImage: image, size: NSSize(width: width, height: height))
        }
    }

    func update(playing: Bool, visible: Bool) {
        self.playing = playing
        self.visible = visible
        let shouldAnimate = playing && visible && !frames.isEmpty &&
            !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard shouldAnimate else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        frameStartedAt = ProcessInfo.processInfo.systemUptime - Double(frameIndex) / 12
        let timer = Timer(timeInterval: 1.0 / 24, repeats: true) { [weak self] _ in
            guard let self else { return }
            let elapsed = ProcessInfo.processInfo.systemUptime - self.frameStartedAt
            let index = Int(elapsed * 12) % self.frames.count
            guard index != self.frameIndex else { return }
            self.frameIndex = index
            self.onFrameChange?()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func draw(in rect: NSRect) {
        guard frames.indices.contains(frameIndex) else { return }
        frames[frameIndex].draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                                respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
    }

    @objc private func motionPreferenceChanged() {
        update(playing: playing, visible: visible)
    }
}

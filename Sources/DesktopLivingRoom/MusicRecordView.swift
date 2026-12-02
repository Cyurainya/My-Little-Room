import AppKit

final class MusicRecordView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let disc = bounds.insetBy(dx: 2, dy: 2)
        NSColor(calibratedRed: 0.18, green: 0.15, blue: 0.13, alpha: 1).setFill()
        NSBezierPath(ovalIn: disc).fill()
        NSColor(calibratedRed: 0.75, green: 0.63, blue: 0.46, alpha: 0.24).setStroke()
        for inset in stride(from: CGFloat(7), through: 21, by: 4) {
            let groove = NSBezierPath(ovalIn: disc.insetBy(dx: inset, dy: inset))
            groove.lineWidth = 0.65
            groove.stroke()
        }
        let label = disc.insetBy(dx: disc.width * 0.32, dy: disc.height * 0.32)
        NSColor(calibratedRed: 0.22, green: 0.38, blue: 0.29, alpha: 1).setFill()
        NSBezierPath(ovalIn: label).fill()
        NSColor(calibratedRed: 1, green: 0.92, blue: 0.76, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: bounds.midX - 2, y: bounds.midY - 2, width: 4, height: 4)).fill()
    }
}

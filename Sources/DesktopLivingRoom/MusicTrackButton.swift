import AppKit

final class MusicTrackButton: NSButton {
    private let track: RoomTrack
    private let selected: Bool
    private var hovering = false
    private var area: NSTrackingArea?
    override var isFlipped: Bool { true }

    init(track: RoomTrack, selected: Bool, target: AnyObject?, action: Selector) {
        self.track = track
        self.selected = selected
        super.init(frame: .zero)
        self.target = target
        self.action = action
        title = track.title
        isBordered = false
        setAccessibilityLabel([track.title, track.artist].compactMap { $0 }.joined(separator: "，"))
        setAccessibilityValue(selected ? "当前曲目" : "")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        self.area = area
    }

    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }

    override func draw(_ dirtyRect: NSRect) {
        if selected || hovering || isHighlighted {
            let background = selected ? NSColor(calibratedRed: 0.26, green: 0.42, blue: 0.32, alpha: 0.65) : NSColor.white.withAlphaComponent(0.08)
            background.setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 7, yRadius: 7).fill()
        }
        let textColor = NSColor(calibratedRed: 1, green: 0.96, blue: 0.85, alpha: 1)
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (track.title as NSString).draw(in: NSRect(x: 12, y: 7, width: bounds.width - 24, height: 17), withAttributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: selected ? .semibold : .medium),
            .foregroundColor: textColor, .paragraphStyle: paragraph
        ])
        ((track.artist ?? "本地音乐") as NSString).draw(in: NSRect(x: 12, y: 25, width: bounds.width - 24, height: 14), withAttributes: [
            .font: NSFont.systemFont(ofSize: 10), .foregroundColor: textColor.withAlphaComponent(0.75), .paragraphStyle: paragraph
        ])
        if window?.firstResponder === self {
            NSColor.keyboardFocusIndicatorColor.setStroke()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 6, yRadius: 6).stroke()
        }
    }
}

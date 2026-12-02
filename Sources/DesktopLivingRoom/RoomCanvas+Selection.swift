import AppKit

extension RoomCanvas {
    func updateMarquee(from start: NSPoint, to point: NSPoint) {
        guard selectionRect != nil || hypot(point.x - start.x, point.y - start.y) > 5 else { return }
        let rectangle = NSRect(x: min(start.x, point.x), y: min(start.y, point.y),
                               width: abs(point.x - start.x), height: abs(point.y - start.y))
        selectionRect = rectangle
        let intersecting = itemBounds().filter { rectangle.intersects($0.value) }.map(\.key)
        selectedPaths = selectionBeforeDrag.union(intersecting)
        selectedPath = selectedPaths.sorted().first
        hoveredShelfPath = nil
        needsDisplay = true
    }

    func drawMarquee() {
        guard let selectionRect else { return }
        NSColor.systemBlue.withAlphaComponent(0.16).setFill()
        selectionRect.fill()
        NSColor.systemBlue.withAlphaComponent(0.85).setStroke()
        let outline = NSBezierPath(rect: selectionRect.insetBy(dx: 0.5, dy: 0.5))
        outline.lineWidth = 1
        outline.stroke()
    }
}

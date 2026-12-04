import AppKit

extension RoomCanvas {
    func isWindowGlass(at point: NSPoint) -> Bool {
        let region = snowWindowBounds
        guard region.contains(point), let bitmap = windowForegroundBitmap else { return false }
        let x = Int((point.x - region.minX) / region.width * CGFloat(bitmap.pixelsWide))
        let y = Int((point.y - region.minY) / region.height * CGFloat(bitmap.pixelsHigh))
        return (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 1) < 0.4
    }

    func beginWindowDrawing(at point: NSPoint) -> Bool {
        guard isWindowGlass(at: point) else { return false }
        windowDrawingActive = true
        windowDrawingNeedsNewSegment = true
        windowDrawings.append(WindowDrawingStroke(segments: []))
        appendWindowDrawing(at: point)
        return true
    }

    func appendWindowDrawing(at point: NSPoint) {
        guard windowDrawingActive, !windowDrawings.isEmpty else { return }
        guard isWindowGlass(at: point) else {
            windowDrawingNeedsNewSegment = true
            return
        }
        // Store artwork coordinates so writing follows the glass when the room resizes.
        let location = artworkCoordinates(NSRect(origin: point, size: .zero)).origin
        let index = windowDrawings.count - 1
        if windowDrawingNeedsNewSegment {
            windowDrawings[index].segments.append([location])
            windowDrawingNeedsNewSegment = false
        } else if let last = windowDrawings[index].segments.last?.last,
                  hypot(location.x - last.x, location.y - last.y) >= 1.5 {
            let segment = windowDrawings[index].segments.count - 1
            windowDrawings[index].segments[segment].append(location)
        }
        setNeedsDisplay(snowWindowBounds)
    }

    func finishWindowDrawing() {
        guard windowDrawingActive else { return }
        windowDrawingActive = false
        windowDrawingNeedsNewSegment = false
        windowDrawings[windowDrawings.count - 1].finishedAt = ProcessInfo.processInfo.systemUptime
        setNeedsDisplay(snowWindowBounds)
    }

    func drawWindowFog() {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let region = snowWindowBounds
        let scale = artworkBounds.width / Self.artworkSize.width
        let now = ProcessInfo.processInfo.systemUptime
        context.saveGState()
        context.clip(to: region)
        // Erase only the isolated fog layer, revealing the room and snowfall underneath.
        context.beginTransparencyLayer(in: region, auxiliaryInfo: nil)
        NSColor(calibratedRed: 0.92, green: 0.96, blue: 0.98, alpha: 0.30).setFill()
        region.fill()
        let mist = NSColor(calibratedRed: 0.95, green: 0.98, blue: 1, alpha: 0.18)
        NSGradient(starting: mist, ending: mist.withAlphaComponent(0))?
            .draw(in: NSBezierPath(ovalIn: region.insetBy(dx: -region.width * 0.25,
                                                       dy: -region.height * 0.1)),
                  relativeCenterPosition: NSPoint(x: 0, y: 0.85))
        context.setBlendMode(.destinationOut)
        context.setLineWidth(12 * scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for stroke in windowDrawings {
            let opacity = stroke.opacity(at: now)
            context.setStrokeColor(NSColor.white.withAlphaComponent(opacity).cgColor)
            context.setFillColor(NSColor.white.withAlphaComponent(opacity).cgColor)
            for segment in stroke.segments {
                let points = segment.map { artworkRect(NSRect(origin: $0, size: .zero)).origin }
                guard let first = points.first else { continue }
                if points.count == 1 {
                    context.fillEllipse(in: NSRect(x: first.x - 6 * scale, y: first.y - 6 * scale,
                                                   width: 12 * scale, height: 12 * scale))
                    continue
                }
                let path = CGMutablePath()
                path.move(to: first)
                for index in 1..<points.count {
                    let previous = points[index - 1]
                    let current = points[index]
                    path.addQuadCurve(to: NSPoint(x: (previous.x + current.x) / 2,
                                                 y: (previous.y + current.y) / 2),
                                      control: previous)
                }
                path.addLine(to: points[points.count - 1])
                context.addPath(path)
                context.strokePath()
            }
        }
        context.endTransparencyLayer()
        context.restoreGState()
    }
}

import AppKit

extension RoomCanvas {
    @objc func roomMotionPreferenceChanged() {
        roomEffectsTimer?.invalidate()
        roomEffectsTimer = nil
        updateRoomEffects()
        needsDisplay = true
    }

    func updateRoomEffects() {
        let visible = window?.isVisible == true && !NSApp.isHidden
        guard visible else {
            finishWindowDrawing()
            roomEffectsTimer?.invalidate()
            roomEffectsTimer = nil
            return
        }
        guard roomEffectsTimer == nil else { return }
        let interval = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.25 : 1.0 / 24
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.advanceTea(at: ProcessInfo.processInfo.systemUptime)
            self.windowDrawings.removeAll { $0.opacity(at: ProcessInfo.processInfo.systemUptime) == 0 }
            self.setNeedsDisplay(self.snowWindowBounds)
            if self.fireplaceIsOn { self.setNeedsDisplay(self.fireplaceBounds) }
            if self.teaHeatStartedAt > 0 { self.setNeedsDisplay(self.teaEffectsBounds) }
            if ProcessInfo.processInfo.systemUptime - self.catClickedAt < 1.3 {
                self.setNeedsDisplay(self.catBounds.insetBy(dx: -18, dy: -10))
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        roomEffectsTimer = timer
    }

    func advanceTea(at now: TimeInterval) {
        if teaStage == .pouring, now - teaStageStartedAt >= 1.8 {
            teaStage = .brewing
            teaStageStartedAt += 1.8
            showMessage("热水倒好了，茶正在慢慢泡开")
        }
        if teaStage == .brewing, now - teaStageStartedAt >= 2.6 {
            teaStage = .ready
            soundPlayer.play(.teaReady)
            showMessage("茶泡好了，小心烫")
        }
    }

    func drawSnow() {
        guard windowForegroundImage != nil else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let time = reduced ? 0 : ProcessInfo.processInfo.systemUptime
        let region = snowWindowBounds
        let scale = artworkBounds.width / Self.artworkSize.width
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: region).addClip()
        for index in 0..<72 {
            let depth = Double(index % 5) / 4
            let y = (Double(index) * 73.7 + time * (7 + depth * 13)).truncatingRemainder(dividingBy: 495)
            let drift = sin(time * (0.35 + depth * 0.2) + Double(index) * 1.7) * (8 + depth * 13)
            let x = (Double(index) * 127.3 + drift + 530).truncatingRemainder(dividingBy: 530)
            let point = NSPoint(x: region.minX + CGFloat(x) * scale, y: region.minY + CGFloat(y) * scale)
            let radius = CGFloat(2.4 + depth * 3) * scale
            NSColor(calibratedRed: 0.98, green: 0.99, blue: 1, alpha: 0.40 + depth * 0.32).setFill()
            NSBezierPath(ovalIn: NSRect(x: point.x - radius, y: point.y - radius,
                                       width: radius * 2, height: radius * 2)).fill()
        }
        drawWindowFog()
        windowForegroundImage?.draw(in: region, from: .zero, operation: .sourceOver, fraction: 1,
                                   respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
    }

    func drawFire(_ image: NSImage) {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let time = reduced ? 0 : ProcessInfo.processInfo.systemUptime
        let base = artworkRect(NSRect(x: 1735, y: 700, width: 175, height: 215))
        let pulse = reduced ? 1 : 1 + 0.035 * sin(time * 7) + 0.018 * sin(time * 13)
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.transformStruct = NSAffineTransformStruct(
            m11: 1 + CGFloat(sin(time * 4.3)) * 0.025, m12: 0,
            m21: CGFloat(sin(time * 3.1)) * 0.035, m22: CGFloat(pulse),
            tX: base.midX, tY: base.maxY
        )
        transform.concat()
        image.draw(in: NSRect(x: -base.width / 2, y: -base.height,
                              width: base.width, height: base.height),
                   from: .zero, operation: .sourceOver, fraction: 0.94 + 0.06 * sin(time * 9),
                   respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
    }

    func drawCat() {
        let rect = catBounds
        let elapsed = ProcessInfo.processInfo.systemUptime - catClickedAt
        let reacting = elapsed >= 0 && elapsed < 1.2
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let angle = reacting && !reduced ? sin(elapsed * .pi * 4) * 11 * sin(elapsed / 1.2 * .pi) : 0
        let pivot = NSPoint(x: rect.minX + rect.width * 0.25, y: rect.minY + rect.height * 0.91)
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: pivot.x, yBy: pivot.y)
        transform.rotate(byDegrees: CGFloat(angle))
        transform.translateX(by: -pivot.x, yBy: -pivot.y)
        transform.concat()
        catTailImage?.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                           respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
        catBodyImage?.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1,
                           respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        if reacting, elapsed < 0.65 {
            let opening = sin(min(elapsed / 0.65, 1) * .pi)
            let mouth = NSRect(x: rect.minX + rect.width * 0.799,
                               y: rect.minY + rect.height * 0.282,
                               width: rect.width * 0.023, height: rect.height * CGFloat(opening) * 0.035)
            NSColor(calibratedRed: 0.30, green: 0.14, blue: 0.10, alpha: 0.85).setFill()
            NSBezierPath(ovalIn: mouth).fill()
        }
    }
}

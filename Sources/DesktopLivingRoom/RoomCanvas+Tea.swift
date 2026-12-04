import AppKit

extension RoomCanvas {
    func beginPropDrag(at point: NSPoint) -> Bool {
        let prop: RoomProp
        let rect: NSRect
        if matchesBounds.insetBy(dx: -5, dy: -5).contains(point) {
            prop = .matches
            rect = matchesBounds
        } else if kettleBounds.insetBy(dx: -5, dy: -5).contains(point), teaStage != .pouring {
            prop = .kettle
            rect = kettleBounds
        } else if teaBagBounds.insetBy(dx: -8, dy: -8).contains(point), teaStage == .empty || teaStage == .ready {
            prop = .teaBag
            rect = teaBagBounds
        } else { return false }
        propDrag = RoomPropDrag(prop: prop, startPoint: point,
                               grabOffset: NSSize(width: point.x - rect.midX, height: point.y - rect.midY),
                               point: point)
        return true
    }

    func finishPropDrag(_ drag: RoomPropDrag, at point: NSPoint) {
        switch drag.prop {
        case .matches:
            guard drag.moved, fireplaceBounds.contains(point) else {
                showMessage("把火柴拖到炉膛，松手点火")
                return
            }
            guard !fireplaceIsOn else { return }
            fireplaceIsOn = true
            UserDefaults.standard.set(true, forKey: fireplaceStateKey)
            soundPlayer.play(.matchStrike)
            soundPlayer.play(.fireOn)
            showMessage("壁炉已点燃")
            updateRoomEffects()
        case .teaBag:
            guard !drag.moved || teaCupBounds.insetBy(dx: -8, dy: -8).contains(point) else { return }
            teaStage = .bagAdded
            teaHeatStartedAt = 0
            soundPlayer.play(.teaBag)
            showMessage("茶包放好了，把茶壶移到杯子上倒水")
        case .kettle:
            guard !drag.moved || teaCupBounds.insetBy(dx: -8, dy: -8).contains(point) else { return }
            guard teaStage == .bagAdded else {
                showMessage(teaStage == .empty ? "先把茶包放进杯子，再倒水" : "茶正在泡，稍等一会儿")
                return
            }
            teaStage = .pouring
            teaStageStartedAt = ProcessInfo.processInfo.systemUptime
            teaHeatStartedAt = teaStageStartedAt
            soundPlayer.play(.teaPour)
            updateRoomEffects()
        }
    }

    func drawRoomProp(_ prop: RoomProp, image: NSImage?, in rect: NSRect, angle: CGFloat = 0) {
        var destination = rect
        if let drag = propDrag, drag.prop == prop {
            destination.origin = NSPoint(x: drag.point.x - drag.grabOffset.width - rect.width / 2,
                                         y: drag.point.y - drag.grabOffset.height - rect.height / 2)
        }
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: destination.midX, yBy: destination.midY)
        transform.rotate(byDegrees: angle)
        transform.concat()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.18)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 1, height: -2)
        shadow.set()
        image?.draw(in: NSRect(x: -destination.width / 2, y: -destination.height / 2,
                              width: destination.width, height: destination.height),
                    from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true,
                    hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
    }

    func drawTea() {
        let now = ProcessInfo.processInfo.systemUptime
        if teaStage == .empty || teaStage == .ready {
            drawRoomProp(.teaBag, image: teaBagImage, in: teaBagBounds)
        }
        if teaStage != .empty {
            let liquid = artworkRect(NSRect(x: 960, y: 882, width: 80, height: 17))
            let brewed = teaStage == .brewing ? min((now - teaStageStartedAt) / 2.6, 1) : teaStage == .ready ? 1 : 0
            NSColor(calibratedRed: 0.69 - brewed * 0.18, green: 0.40 - brewed * 0.10,
                    blue: 0.16 - brewed * 0.07, alpha: 0.80).setFill()
            NSBezierPath(ovalIn: liquid).fill()
            let string = NSBezierPath()
            let start = artworkRect(NSRect(x: 1023, y: 890, width: 1, height: 1)).origin
            let end = artworkRect(NSRect(x: 1040, y: 928, width: 1, height: 1)).origin
            string.move(to: start)
            string.curve(to: end, controlPoint1: NSPoint(x: end.x, y: start.y),
                         controlPoint2: NSPoint(x: end.x - 2, y: end.y - 8))
            NSColor(calibratedRed: 0.86, green: 0.78, blue: 0.57, alpha: 1).setStroke()
            string.lineWidth = max(0.7, artworkBounds.width / Self.artworkSize.width)
            string.stroke()
            teaTagImage?.draw(in: artworkRect(NSRect(x: 1034, y: 925, width: 14, height: 20)),
                              from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        var kettle = kettleBounds
        var tilt: CGFloat = 0
        if teaStage == .pouring {
            let elapsed = now - teaStageStartedAt
            let lift = CGFloat(min(elapsed / 0.22, 1) * min(max((1.8 - elapsed) / 0.28, 0), 1))
            let lifted = artworkRect(NSRect(x: 1020, y: 765, width: 132, height: 160))
            kettle = NSRect(x: kettle.minX + (lifted.minX - kettle.minX) * lift,
                            y: kettle.minY + (lifted.minY - kettle.minY) * lift,
                            width: kettle.width + (lifted.width - kettle.width) * lift,
                            height: kettle.height + (lifted.height - kettle.height) * lift)
            tilt = -25 * lift
            if elapsed > 0.22, elapsed < 1.52 {
                let stream = NSBezierPath()
                let start = artworkRect(NSRect(x: 1030, y: 869, width: 1, height: 1)).origin
                let end = artworkRect(NSRect(x: 994, y: 889, width: 1, height: 1)).origin
                stream.move(to: start)
                stream.curve(to: end, controlPoint1: NSPoint(x: start.x - 7, y: start.y + 5),
                             controlPoint2: NSPoint(x: end.x + 3, y: end.y - 9))
                NSColor(calibratedRed: 0.80, green: 0.91, blue: 0.95, alpha: 0.75).setStroke()
                stream.lineWidth = max(1.2, artworkBounds.width / Self.artworkSize.width * 2)
                stream.lineCapStyle = .round
                stream.stroke()
            }
        }
        drawRoomProp(.kettle, image: kettleImage, in: kettle, angle: tilt)
        drawSteam(at: now)
        if let drag = propDrag, drag.prop != .matches,
           teaCupBounds.insetBy(dx: -8, dy: -8).contains(drag.point) {
            NSColor(calibratedRed: 0.98, green: 0.90, blue: 0.65, alpha: 0.8).setStroke()
            let rim = NSBezierPath(ovalIn: artworkRect(NSRect(x: 955, y: 878, width: 90, height: 25)))
            rim.lineWidth = 1.5
            rim.stroke()
        }
    }

    func drawSteam(at now: TimeInterval) {
        guard teaHeatStartedAt > 0, now - teaHeatStartedAt < 120 else { return }
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let time = reduced ? 0 : now - teaHeatStartedAt
        let heat = min((120 - (now - teaHeatStartedAt)) / 20, 1)
        let scale = artworkBounds.width / Self.artworkSize.width
        NSGraphicsContext.saveGraphicsState()
        let haze = NSShadow()
        haze.shadowColor = NSColor.white.withAlphaComponent(0.4 * heat)
        haze.shadowBlurRadius = 5 * scale
        haze.set()
        for index in 0..<3 {
            let phase = (time * 0.28 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
            let opacity = sin(phase * .pi) * 0.35 * heat
            let origin = artworkRect(NSRect(x: 982 + CGFloat(index) * 16, y: 885, width: 1, height: 1)).origin
            let rise = CGFloat(30 + phase * 70) * scale
            let sway = CGFloat(sin(time * 1.6 + Double(index)) * 10) * scale
            let wisp = NSBezierPath()
            wisp.move(to: NSPoint(x: origin.x, y: origin.y - CGFloat(phase) * 25 * scale))
            wisp.curve(to: NSPoint(x: origin.x + sway, y: origin.y - rise),
                       controlPoint1: NSPoint(x: origin.x - 9 * scale, y: origin.y - rise * 0.35),
                       controlPoint2: NSPoint(x: origin.x + 12 * scale + sway, y: origin.y - rise * 0.7))
            NSColor(calibratedRed: 1, green: 0.98, blue: 0.91, alpha: opacity).setStroke()
            wisp.lineWidth = (3 + CGFloat(phase) * 3) * scale
            wisp.lineCapStyle = .round
            wisp.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}

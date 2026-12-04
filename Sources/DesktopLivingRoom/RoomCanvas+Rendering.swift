import AppKit
import Foundation
import ImageIO
import UniformTypeIdentifiers
import ApplicationServices

extension RoomCanvas {
    func showMessage(_ text: String) {
        message = text
        messageUntil = Date().addingTimeInterval(3)
        needsDisplay = true
    }

    func loadArtwork() {
        let root = Bundle.main.resourceURL?.appendingPathComponent("Assets", isDirectory: true)
            ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Assets", isDirectory: true)
        roomImage = NSImage(contentsOf: root.appendingPathComponent("Room/living-room.png"))
        fireImage = NSImage(contentsOf: root.appendingPathComponent("Effects/fire.png"))
        illuminatedLampImage = NSImage(contentsOf: root.appendingPathComponent("Effects/lamp-on.png"))
        trashImage = NSImage(contentsOf: root.appendingPathComponent("Effects/trash-bin.png"))
        kettleImage = NSImage(contentsOf: root.appendingPathComponent("Effects/tea-kettle.png"))
        teaBagImage = NSImage(contentsOf: root.appendingPathComponent("Effects/tea-bag.png"))
        teaTagImage = NSImage(contentsOf: root.appendingPathComponent("Effects/tea-tag.png"))
        matchesImage = NSImage(contentsOf: root.appendingPathComponent("Effects/matches.png"))
        windowForegroundImage = NSImage(contentsOf: root.appendingPathComponent("Effects/window-foreground.png"))
        windowForegroundBitmap = windowForegroundImage?.representations.compactMap { $0 as? NSBitmapImageRep }.first
        catBodyImage = NSImage(contentsOf: root.appendingPathComponent("Effects/cat-body.png"))
        catTailImage = NSImage(contentsOf: root.appendingPathComponent("Effects/cat-tail.png"))
        recordAnimation.load(from: root.appendingPathComponent("Effects/record-playing.png"))
        typography.loadClockFont(from: root.appendingPathComponent("Fonts/room-clock.ttf"))
        soundPlayer.load(from: root.appendingPathComponent("Sounds", isDirectory: true))
        bookImages = (1...8).compactMap { index in
            NSImage(contentsOf: root.appendingPathComponent("Books/book-\(String(format: "%02d", index)).png"))
        }.map(Self.trimmedArtwork)
        let openings = [
            NSRect(x: 0.122, y: 0.120, width: 0.753, height: 0.718),
            NSRect(x: 0.141, y: 0.221, width: 0.714, height: 0.558),
            NSRect(x: 0.108, y: 0.159, width: 0.778, height: 0.726)
        ]
        frameImages = (1...3).compactMap { index in
            let path = root.appendingPathComponent("Frames/frame-\(String(format: "%02d", index)).png")
            guard let image = NSImage(contentsOf: path) else { return nil }
            return PictureFrame(image: Self.trimmedArtwork(image), opening: openings[index - 1])
        }
        storageBox = NSImage(contentsOf: root.appendingPathComponent("Storage/storage-box.png")).map(Self.trimmedArtwork)
    }

    static func trimmedArtwork(_ image: NSImage) -> NSImage {
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return image }
        let bitmap = NSBitmapImageRep(cgImage: source)
        guard bitmap.hasAlpha, bitmap.bitsPerSample == 8, !bitmap.isPlanar,
              let pixels = bitmap.bitmapData else { return image }
        let pixelStride = bitmap.bitsPerPixel / 8
        let alphaOffset = bitmap.bitmapFormat.contains(.alphaFirst) ? 0 : bitmap.samplesPerPixel - 1
        var minX = bitmap.pixelsWide
        var minY = bitmap.pixelsHigh
        var maxX = -1
        var maxY = -1
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                let offset = y * bitmap.bytesPerRow + x * pixelStride + alphaOffset
                guard pixels[offset] > 16 else { continue }
                minX = min(minX, x)
                minY = min(minY, y)
                maxX = max(maxX, x)
                maxY = max(maxY, y)
            }
        }
        guard maxX >= minX, maxY >= minY,
              let cropped = bitmap.cgImage?.cropping(to: CGRect(
                x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1
              )) else { return image }
        return NSImage(cgImage: cropped, size: NSSize(width: cropped.width, height: cropped.height))
    }

    func renderRoom(in dirtyRect: NSRect) {
        guard NSGraphicsContext.current != nil else { return }
        NSColor(calibratedRed: 0.11, green: 0.15, blue: 0.19, alpha: 1).setFill()
        bounds.fill()
        if let roomImage {
            roomImage.draw(in: artworkBounds, from: .zero, operation: .sourceOver, fraction: 1,
                           respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        }
        drawSnow()
        recordAnimation.draw(in: artworkRect(NSRect(x: 136, y: 698, width: 151, height: 40)))
        drawTrash()
        drawTea()
        drawRoomProp(.matches, image: matchesImage, in: matchesBounds)
        drawCat()
        drawClock()
        let boundsByPath = itemBounds()
        let drawingItems = items.filter { $0.path != selectedPath && $0.path != hoveredShelfPath }
            + items.filter { $0.path == selectedPath && $0.path != hoveredShelfPath }
            + items.filter { $0.path == hoveredShelfPath }
        for item in drawingItems {
            guard let base = boundsByPath[item.path] else { continue }
            let destination = item.kind == .shelf ? shelfDisplayBounds(for: item.path, in: base) : base
            draw(item, in: destination)
            if selectedPaths.contains(item.path) {
                if item.kind == .photo {
                    NSColor.systemBlue.setStroke()
                    let outline = NSBezierPath(rect: destination)
                    outline.lineWidth = 2
                    outline.stroke()
                    NSColor.white.setFill()
                    NSColor.systemBlue.setStroke()
                    let handle = NSBezierPath(roundedRect: photoResizeHandle(in: destination), xRadius: 2, yRadius: 2)
                    handle.fill()
                    handle.stroke()
                } else {
                    NSColor.systemBlue.withAlphaComponent(0.24).setFill()
                    NSBezierPath(roundedRect: destination.insetBy(dx: -4, dy: -4), xRadius: 5, yRadius: 5).fill()
                }
            }
        }
        for url in desktopFiles where !items.contains(where: { $0.path == url.path }) {
            guard let destination = boundsByPath[url.path] else { continue }
            drawDesktopFile(url, in: destination)
            if selectedPaths.contains(url.path) {
                NSColor.systemBlue.withAlphaComponent(0.24).setFill()
                NSBezierPath(roundedRect: destination.insetBy(dx: -4, dy: -4), xRadius: 5, yRadius: 5).fill()
            }
        }
        drawLighting()
        drawMarquee()
        if let path = hoveredShelfPath, let base = boundsByPath[path] {
            drawShelfFilename(path, below: shelfDisplayBounds(for: path, in: base))
        }
        if desktopReadError != nil || Date() < messageUntil {
            let toast = rect(0.35, 0.90, 0.30, 0.05)
            NSColor.black.withAlphaComponent(0.68).setFill()
            NSBezierPath(roundedRect: toast, xRadius: 10, yRadius: 10).fill()
            drawText(desktopReadError ?? message, in: toast.insetBy(dx: 12, dy: 5), size: 13, color: .white, alignment: .center)
        }
    }

    func drawClock() {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        let destination = clockBounds
        let scale = artworkBounds.width / Self.artworkSize.width
        let attributes: [NSAttributedString.Key: Any] = [
            .font: typography.clockFont(size: 35 * scale),
            .foregroundColor: RoomTypography.clockColor,
            .strokeColor: RoomTypography.clockColor,
            .strokeWidth: -2.2
        ]
        let text = NSAttributedString(string: formatter.string(from: Date()), attributes: attributes)
        let size = text.size()
        NSGraphicsContext.saveGraphicsState()
        // Align the clock with the horizontal frame above the felt board.
        let wallTransform = NSAffineTransform()
        wallTransform.transformStruct = NSAffineTransformStruct(
            m11: 1, m12: 0, m21: 0, m22: 1,
            tX: destination.midX, tY: destination.midY
        )
        wallTransform.concat()
        text.draw(at: NSPoint(x: -size.width / 2, y: -size.height / 2))
        NSGraphicsContext.restoreGraphicsState()
    }

    func drawLighting() {
        NSColor(calibratedRed: 0.025, green: 0.035, blue: 0.075,
                alpha: lampIsOn ? 0.02 : 0.55).setFill()
        bounds.fill()
        if lampIsOn {
            let warm = NSColor(calibratedRed: 1, green: 0.74, blue: 0.32, alpha: 1)
            NSColor(calibratedRed: 1, green: 0.88, blue: 0.70, alpha: 0.13).setFill()
            bounds.fill()
            drawGlow(in: NSRect(x: 1050, y: 285, width: 650, height: 720), color: warm, strength: 0.20)
            drawGlow(in: NSRect(x: 1220, y: 550, width: 350, height: 310), color: warm, strength: 0.32)
            if let illuminatedLampImage {
                illuminatedLampImage.draw(in: lampBounds,
                                          from: .zero, operation: .sourceOver, fraction: 1,
                                          respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
            }
        }
        if fireplaceIsOn {
            let orange = NSColor(calibratedRed: 1, green: 0.43, blue: 0.12, alpha: 1)
            let flicker: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 :
                1 + CGFloat(sin(ProcessInfo.processInfo.systemUptime * 7)) * 0.08
            drawGlow(in: NSRect(x: 1480, y: 510, width: 590, height: 600), color: orange, strength: 0.18 * flicker)
            drawGlow(in: NSRect(x: 1610, y: 730, width: 390, height: 270), color: orange, strength: 0.30 * flicker)
            if let fireImage {
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: fireplaceBounds, xRadius: fireplaceBounds.width * 0.3,
                             yRadius: fireplaceBounds.height * 0.3).addClip()
                drawFire(fireImage)
                NSGraphicsContext.restoreGraphicsState()
            }
        }
    }

    func drawGlow(in pixels: NSRect, color: NSColor, strength: CGFloat) {
        let region = artworkRect(pixels)
        var locations: [CGFloat] = [0, 0.35, 1]
        let colors = [color.withAlphaComponent(strength), color.withAlphaComponent(strength * 0.55),
                      color.withAlphaComponent(0)]
        NSGradient(colors: colors, atLocations: &locations, colorSpace: .deviceRGB)?
            .draw(in: NSBezierPath(ovalIn: region), relativeCenterPosition: .zero)
    }

    func draw(_ item: DisplayItem, in destination: NSRect) {
        let url = URL(fileURLWithPath: item.path)
        guard FileManager.default.fileExists(atPath: url.path) else {
            drawText("原文件不可用", in: destination, size: 10, color: .white, alignment: .center)
            return
        }
        switch item.kind {
        case .shelf:
            shelfArtwork(for: item)?.draw(in: destination, from: .zero, operation: .sourceOver,
                                          fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        case .photo:
            guard let frame = pictureFrame(for: item) else { return }
            let opening = NSRect(x: destination.minX + frame.opening.minX * destination.width,
                                 y: destination.minY + frame.opening.minY * destination.height,
                                 width: frame.opening.width * destination.width,
                                 height: frame.opening.height * destination.height)
            if let photo = NSImage(contentsOf: url) { drawAspectFill(photo, in: opening) }
            frame.image.draw(in: destination, from: .zero, operation: .sourceOver,
                             fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        }
    }

    func drawShelfFilename(_ path: String, below book: NSRect) {
        let name = URL(fileURLWithPath: path).lastPathComponent
        let font = NSFont.systemFont(ofSize: 12, weight: .medium)
        let measured = (name as NSString).size(withAttributes: [.font: font]).width
        let width = min(measured + 20, min(340, bounds.width - 16))
        let label = NSRect(x: min(max(book.midX - width / 2, 8), bounds.maxX - width - 8),
                           y: min(book.maxY + 6, bounds.maxY - 34), width: width, height: 26)
        NSColor.black.withAlphaComponent(0.82).setFill()
        NSBezierPath(roundedRect: label, xRadius: 7, yRadius: 7).fill()
        drawText(name, in: label.insetBy(dx: 10, dy: 5), size: 12, color: .white,
                 alignment: .center, weight: .medium)
    }

    func pictureFrame(for item: DisplayItem) -> PictureFrame? {
        guard !frameImages.isEmpty else { return nil }
        return frameImages[abs(item.style % frameImages.count)]
    }

    func desktopThumbnail(for url: URL) -> NSImage? {
        guard isImage(url) else { return nil }
        let metadata = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let key = "\(url.path)\u{0}\(metadata?.contentModificationDate?.timeIntervalSince1970 ?? 0)\u{0}\(metadata?.fileSize ?? 0)" as NSString
        if let cached = desktopThumbnails.object(forKey: key) { return cached }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 128
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let image = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
        desktopThumbnails.setObject(image, forKey: key, cost: thumbnail.bytesPerRow * thumbnail.height)
        return image
    }

    func drawDesktopFile(_ url: URL, in destination: NSRect) {
        let icon = desktopThumbnail(for: url) ?? NSWorkspace.shared.icon(forFile: url.path)
        let iconSize = min(destination.width * 0.68, 56)
        let scale = iconSize / max(icon.size.width, icon.size.height)
        let size = NSSize(width: icon.size.width * scale, height: icon.size.height * scale)
        icon.draw(in: NSRect(x: destination.midX - size.width / 2,
                             y: destination.minY + 2 + (iconSize - size.height) / 2,
                             width: size.width, height: size.height), from: .zero,
                  operation: .sourceOver, fraction: 1, respectFlipped: true,
                  hints: [.interpolation: NSImageInterpolation.high])
        drawText(url.deletingPathExtension().lastPathComponent,
                 in: NSRect(x: destination.minX, y: destination.minY + iconSize + 6,
                            width: destination.width, height: 28),
                 size: 11, color: .white, alignment: .center)
    }

    func drawAspectFill(_ image: NSImage, in destination: NSRect) {
        guard image.size.width > 0, image.size.height > 0 else { return }
        let scale = max(destination.width / image.size.width, destination.height / image.size.height)
        let size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: destination).addClip()
        image.draw(in: NSRect(x: destination.midX - size.width / 2, y: destination.midY - size.height / 2,
                              width: size.width, height: size.height), from: .zero,
                   operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
    }

    func drawText(_ value: String, in destination: NSRect, size: CGFloat,
                          color: NSColor, alignment: NSTextAlignment, weight: NSFont.Weight = .regular) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byTruncatingTail
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.75)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: 1)
        (value as NSString).draw(in: destination, withAttributes: [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color,
            .paragraphStyle: paragraph,
            .shadow: shadow
        ])
    }

}

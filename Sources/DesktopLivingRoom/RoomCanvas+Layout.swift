import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

extension RoomCanvas {
    static let artworkSize = NSSize(width: 2048, height: 1360)

    // Usable shelf sections avoid the ornaments, trees and record player painted into the background.
    // Coordinates use the original image pixels, with y increasing downwards.
    static let shelfSlots: [NSRect] = {
        let sections: [(left: CGFloat, right: CGFloat, topLeft: CGFloat, topRight: CGFloat, count: Int)] = [
            (250, 638, 226, 226, 4),
            (410, 540, 388, 388, 2),
            (250, 535, 543, 543, 4)
        ]
        return sections.flatMap { section in
            let cellWidth = (section.right - section.left) / CGFloat(section.count)
            return (0..<section.count).map { column in
                let fraction = (CGFloat(column) + 0.5) / CGFloat(section.count)
                let baseline = section.topLeft + (section.topRight - section.topLeft) * fraction
                return NSRect(x: section.left + CGFloat(column) * cellWidth + 3,
                              y: baseline - 130, width: cellWidth - 6, height: 130)
            }
        }
    }()

    static let feltBoard = NSRect(x: 1305, y: 190, width: 290, height: 290)
    static let photoSlots: [NSRect] = (0..<6).map { index in
        NSRect(x: 1315 + CGFloat(index % 3) * 90,
               y: 210 + CGFloat(index / 3) * 120, width: 80, height: 110)
    }

    static func bottomAlignedRect(imageSize: NSSize, in slot: NSRect) -> NSRect {
        let scale = min(slot.width / imageSize.width, slot.height / imageSize.height)
        let size = NSSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return NSRect(x: slot.midX - size.width / 2, y: slot.maxY - size.height,
                      width: size.width, height: size.height)
    }

    func shelfArtwork(for item: DisplayItem) -> NSImage? {
        let url = URL(fileURLWithPath: item.path)
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { return storageBox }
        guard !bookImages.isEmpty else { return nil }
        return bookImages[abs(item.style % bookImages.count)]
    }

    var artworkBounds: NSRect {
        let visible: NSRect
        if let window, let screen = window.screen {
            visible = bounds.intersection(convert(window.convertFromScreen(screen.visibleFrame), from: nil))
        } else {
            visible = bounds
        }
        let scale = max(bounds.width / Self.artworkSize.width, bounds.height / Self.artworkSize.height)
        let size = NSSize(width: Self.artworkSize.width * scale, height: Self.artworkSize.height * scale)
        let centeredY = bounds.midY - size.height / 2
        // Keep the top shelf below the menu bar while the artwork fills the screen.
        let shelfTop = Self.shelfSlots.map(\.minY).min() ?? 0
        let originY = min(bounds.minY, max(centeredY, visible.minY + 12 - shelfTop * scale))
        return NSRect(x: bounds.midX - size.width / 2, y: originY,
                      width: size.width, height: size.height)
    }

    func rect(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> NSRect {
        let artwork = artworkBounds
        return NSRect(x: artwork.minX + artwork.width * x, y: artwork.minY + artwork.height * y,
                      width: artwork.width * width, height: artwork.height * height)
    }

    func artworkRect(_ pixels: NSRect) -> NSRect {
        rect(pixels.minX / Self.artworkSize.width, pixels.minY / Self.artworkSize.height,
             pixels.width / Self.artworkSize.width, pixels.height / Self.artworkSize.height)
    }

    func artworkCoordinates(_ screenRect: NSRect) -> NSRect {
        let artwork = artworkBounds
        let scale = Self.artworkSize.width / artwork.width
        return NSRect(x: (screenRect.minX - artwork.minX) * scale,
                      y: (screenRect.minY - artwork.minY) * scale,
                      width: screenRect.width * scale, height: screenRect.height * scale)
    }

    // Keep both the full frame and its resize handle in the visible felt-board area.
    var photoEditingBounds: NSRect { photoBounds.intersection(bounds).insetBy(dx: 2, dy: 2) }

    static func constrainedPhotoRect(_ proposed: NSRect, aspect: CGFloat, within board: NSRect) -> NSRect {
        guard !board.isEmpty, aspect.isFinite, aspect > 0,
              proposed.minX.isFinite, proposed.minY.isFinite, proposed.width.isFinite else { return .zero }
        let maximumWidth = min(board.width, board.height * aspect)
        let minimumWidth = min(max(44, 44 * aspect), maximumWidth)
        let width = min(max(proposed.width, minimumWidth), maximumWidth)
        let height = width / aspect
        return NSRect(x: min(max(proposed.minX, board.minX), board.maxX - width),
                      y: min(max(proposed.minY, board.minY), board.maxY - height),
                      width: width, height: height)
    }

    func photoResizeHandle(in frame: NSRect) -> NSRect {
        NSRect(x: frame.maxX - 12, y: frame.maxY - 12, width: 12, height: 12)
    }

    // Coordinates are relative to the supplied 2048 × 1360 room artwork.
    var shelfBounds: NSRect { artworkRect(NSRect(x: 240, y: 100, width: 410, height: 455)) }
    var photoBounds: NSRect { artworkRect(Self.feltBoard) }
    var clockBounds: NSRect { artworkRect(NSRect(x: 1340, y: 108, width: 230, height: 38)) }
    var lampBounds: NSRect { artworkRect(NSRect(x: 1280, y: 450, width: 190, height: 300)) }
    var fireplaceBounds: NSRect { artworkRect(NSRect(x: 1645, y: 625, width: 310, height: 290)) }
    var recordBounds: NSRect { artworkRect(NSRect(x: 85, y: 570, width: 280, height: 215)) }
    var trashBounds: NSRect {
        Self.bottomAlignedRect(imageSize: trashImage?.size ?? NSSize(width: 300, height: 433),
                               in: artworkRect(NSRect(x: 1360, y: 895, width: 140, height: 200)))
    }
    var trashDropBounds: NSRect { trashBounds.insetBy(dx: -10, dy: -10) }
    var teaCupBounds: NSRect { artworkRect(NSRect(x: 950, y: 875, width: 120, height: 90)) }
    var kettleBounds: NSRect { artworkRect(NSRect(x: 1150, y: 854, width: 100, height: 120)) }
    var teaBagBounds: NSRect { artworkRect(NSRect(x: 994, y: 950, width: 34, height: 40)) }
    var matchesBounds: NSRect { artworkRect(NSRect(x: 1500, y: 700, width: 64, height: 55)) }
    var snowWindowBounds: NSRect { artworkRect(NSRect(x: 700, y: 65, width: 530, height: 495)) }
    var teaEffectsBounds: NSRect { artworkRect(NSRect(x: 890, y: 710, width: 410, height: 300)) }
    var catBounds: NSRect { artworkRect(NSRect(x: 700, y: 685, width: 240, height: 160)) }

    func itemBounds() -> [String: NSRect] {
        var result: [String: NSRect] = [:]
        let books = items.filter { $0.kind == .shelf }
        for (item, artworkSlot) in zip(books, Self.shelfSlots) {
            let slot = artworkRect(artworkSlot)
            let size = shelfArtwork(for: item)?.size ?? slot.size
            result[item.path] = Self.bottomAlignedRect(imageSize: size, in: slot)
        }
        let photos = items.filter { $0.kind == .photo }
        for (item, artworkSlot) in zip(photos, Self.photoSlots) {
            let slot = artworkRect(artworkSlot)
            let frameSize = pictureFrame(for: item)?.image.size ?? slot.size
            var destination = Self.bottomAlignedRect(imageSize: frameSize, in: slot)
            destination.origin.y = slot.midY - destination.height / 2
            if let savedLayout = item.photoLayout {
                var layout = savedLayout
                if item.photoLayoutVersion != 2 {
                    // Preserve the position within the old felt board when upgrading room artwork.
                    let oldBoard = NSRect(x: 1825, y: 245, width: 470, height: 395)
                    let scale = Self.feltBoard.width / oldBoard.width
                    layout = NSRect(x: Self.feltBoard.minX + (layout.minX - oldBoard.minX) * scale,
                                    y: Self.feltBoard.minY + (layout.minY - oldBoard.minY) * scale,
                                    width: layout.width * scale, height: layout.height * scale)
                }
                destination = artworkRect(layout)
            }
            if photoEdit?.path == item.path, let photoDragPreviewRect {
                result[item.path] = photoDragPreviewRect
            } else {
                result[item.path] = Self.constrainedPhotoRect(destination,
                    aspect: frameSize.width / frameSize.height, within: photoEditingBounds)
            }
        }
        let unpresented = desktopFiles.filter { path in !items.contains(where: { $0.path == path.path }) }
        let cellWidth = max(72, min(96, bounds.width * 0.06))
        let rowsPerColumn = max(1, Int((bounds.height - 48) / 102))
        for (index, url) in unpresented.enumerated() {
            let column = index / rowsPerColumn
            let row = index % rowsPerColumn
            result[url.path] = NSRect(
                x: bounds.width - CGFloat(column + 1) * (cellWidth + 12) - 14,
                y: 24 + CGFloat(row) * 102,
                width: cellWidth,
                height: 90
            )
        }
        return result
    }

    func shelfDisplayBounds(for path: String, in destination: NSRect) -> NSRect {
        guard path == hoveredShelfPath else { return destination }
        let size = NSSize(width: destination.width * 1.12, height: destination.height * 1.12)
        return NSRect(x: destination.midX - size.width / 2, y: destination.maxY - size.height,
                      width: size.width, height: size.height)
    }

    func path(at point: NSPoint) -> String? {
        let boundsByPath = itemBounds()
        if let selectedPath, items.contains(where: { $0.path == selectedPath && $0.kind == .photo }),
           boundsByPath[selectedPath]?.contains(point) == true { return selectedPath }
        for item in items.reversed() where item.kind == .photo {
            if boundsByPath[item.path]?.contains(point) == true { return item.path }
        }
        if let hoveredShelfPath, let destination = boundsByPath[hoveredShelfPath],
           shelfDisplayBounds(for: hoveredShelfPath, in: destination).contains(point) {
            return hoveredShelfPath
        }
        for (path, destination) in boundsByPath.sorted(by: { $0.value.width * $0.value.height < $1.value.width * $1.value.height })
            where destination.contains(point) { return path }
        return nil
    }

}

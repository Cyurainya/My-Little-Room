import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

extension RoomCanvas {
    static let artworkSize = NSSize(width: 2848, height: 1600)

    // Usable shelf sections avoid the wreath, ornaments, trees and record player painted into the background.
    // Coordinates use the original image pixels, with y increasing downwards.
    static let shelfSlots: [NSRect] = {
        let sections: [(left: CGFloat, right: CGFloat, topLeft: CGFloat, topRight: CGFloat, count: Int)] = [
            (95, 315, 312, 317, 4),
            (92, 310, 557, 563, 4),
            (575, 714, 808, 812, 2)
        ]
        return sections.flatMap { section in
            let cellWidth = (section.right - section.left) / CGFloat(section.count)
            return (0..<section.count).map { column in
                let fraction = (CGFloat(column) + 0.5) / CGFloat(section.count)
                let baseline = section.topLeft + (section.topRight - section.topLeft) * fraction
                return NSRect(x: section.left + CGFloat(column) * cellWidth + 3,
                              y: baseline - 180, width: cellWidth - 6, height: 180)
            }
        }
    }()

    static let feltBoard = NSRect(x: 1825, y: 245, width: 470, height: 395)
    static let photoSlots: [NSRect] = (0..<6).map { index in
        NSRect(x: 1845 + CGFloat(index % 3) * 145,
               y: 280 + CGFloat(index / 3) * 150, width: 125, height: 135)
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
        let scale = max(bounds.width / Self.artworkSize.width, bounds.height / Self.artworkSize.height)
        let size = NSSize(width: Self.artworkSize.width * scale, height: Self.artworkSize.height * scale)
        return NSRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2,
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

    // Coordinates are relative to the supplied 2848 × 1600 room artwork.
    var shelfBounds: NSRect { rect(75 / 2848, 55 / 1600, 660 / 2848, 770 / 1600) }
    var photoBounds: NSRect { artworkRect(Self.feltBoard) }
    var clockBounds: NSRect { artworkRect(NSRect(x: 2395, y: 375, width: 340, height: 100)) }
    var lampBounds: NSRect { artworkRect(NSRect(x: 1815, y: 570, width: 275, height: 410)) }
    var fireplaceBounds: NSRect { artworkRect(NSRect(x: 2355, y: 830, width: 420, height: 390)) }
    var recordBounds: NSRect { artworkRect(NSRect(x: 80, y: 695, width: 470, height: 315)) }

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
            if let savedLayout = item.photoLayout { destination = artworkRect(savedLayout) }
            result[item.path] = Self.constrainedPhotoRect(destination,
                aspect: frameSize.width / frameSize.height, within: photoEditingBounds)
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

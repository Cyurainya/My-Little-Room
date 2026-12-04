import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

enum DisplayKind: String, Codable {
    case shelf
    case photo
}

struct DisplayItem: Codable {
    var path: String
    var kind: DisplayKind
    var style: Int
    var photoLayout: NSRect? = nil
    var photoLayoutVersion: Int? = nil
}

struct PhotoEdit {
    let path: String
    let startPoint: NSPoint
    let startRect: NSRect
    let originalLayout: NSRect?
    let originalLayoutVersion: Int?
    let resizing: Bool
}

struct PictureFrame {
    let image: NSImage
    // Opening measured relative to the visible frame, after transparent padding is trimmed.
    let opening: NSRect
}

enum RoomProp {
    case teaBag, kettle, matches
}

struct RoomPropDrag {
    let prop: RoomProp
    let startPoint: NSPoint
    let grabOffset: NSSize
    var point: NSPoint
    var moved = false
}

enum TeaStage {
    case empty, bagAdded, pouring, brewing, ready
}

struct WindowDrawingStroke {
    var segments: [[NSPoint]]
    var finishedAt: TimeInterval?

    func opacity(at now: TimeInterval) -> CGFloat {
        guard let finishedAt else { return 1 }
        let progress = min(max((now - finishedAt - 5) / 12, 0), 1)
        return CGFloat(1 - progress * progress * (3 - 2 * progress))
    }
}

final class DragPayload: NSObject, NSPasteboardWriting {
    let url: URL
    let presentationPath: String?

    init(url: URL, presentationPath: String?) {
        self.url = url
        self.presentationPath = presentationPath
    }

    func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        var types: [NSPasteboard.PasteboardType] = [.fileURL]
        if presentationPath != nil {
            types.append(NSPasteboard.PasteboardType("local.desktoplivingroom.presentation"))
        }
        return types
    }

    func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        if type == .fileURL { return url.absoluteString }
        if type.rawValue == "local.desktoplivingroom.presentation" { return presentationPath }
        return nil
    }
}

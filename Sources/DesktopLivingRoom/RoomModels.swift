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

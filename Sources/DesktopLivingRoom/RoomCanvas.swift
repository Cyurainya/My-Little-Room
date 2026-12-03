import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

final class RoomCanvas: NSView, NSDraggingSource {
    let desktopURL = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    let stateStore = RoomStateStore()
    var items: [DisplayItem] = []
    var desktopFiles: [URL] = []
    let desktopThumbnails = NSCache<NSString, NSImage>()
    var roomImage: NSImage?
    var bookImages: [NSImage] = []
    var frameImages: [PictureFrame] = []
    var storageBox: NSImage?
    var fireImage: NSImage?
    var illuminatedLampImage: NSImage?
    var typography = RoomTypography()
    let soundPlayer = RoomSoundPlayer()
    let localMusic = RoomMusicPlayer()
    var musicCard: MusicCard?
    var musicOutsideMonitor: Any?
    var recordClickStart: NSPoint?
    var recordWasDragged = false
    var selectedPath: String?
    var selectedPaths: Set<String> = []
    var selectionStart: NSPoint?
    var selectionBeforeDrag: Set<String> = []
    var selectionRect: NSRect?
    var fileDragStart: NSPoint?
    var hoveredShelfPath: String?
    private var shelfTrackingArea: NSTrackingArea?
    var activeDragPaths: [String] = []
    var photoEdit: PhotoEdit?
    var photoEditCancelled = false
    var clockTimer: Timer?
    var desktopTimer: Timer?
    var lampIsOn = true
    var fireplaceIsOn = true
    var message = ""
    var messageUntil = Date.distantPast
    var desktopReadError: String?
    let lampStateKey = "lampIsOn"
    let fireplaceStateKey = "fireplaceIsOn"

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let shelfTrackingArea { removeTrackingArea(shelfTrackingArea) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        shelfTrackingArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        updateShelfHover(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseEntered(with event: NSEvent) {
        updateShelfHover(at: convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        hoveredShelfPath = nil
        needsDisplay = true
    }

    func updateShelfHover(at point: NSPoint) {
        let hit = path(at: point)
        let hovered = items.first { $0.path == hit && $0.kind == .shelf }?.path
        guard hovered != hoveredShelfPath else { return }
        hoveredShelfPath = hovered
        needsDisplay = true
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        desktopThumbnails.totalCostLimit = 8 * 1024 * 1024
        loadArtwork()
        loadState()
        refreshDesktopFiles()
        lampIsOn = UserDefaults.standard.object(forKey: lampStateKey) as? Bool ?? true
        fireplaceIsOn = UserDefaults.standard.object(forKey: fireplaceStateKey) as? Bool ?? true
        registerForDraggedTypes([.fileURL])
        let clockTimer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.needsDisplay = true
        }
        let desktopTimer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.refreshDesktopFiles()
        }
        self.clockTimer = clockTimer
        self.desktopTimer = desktopTimer
        RunLoop.main.add(clockTimer, forMode: .common)
        RunLoop.main.add(desktopTimer, forMode: .common)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        clockTimer?.invalidate()
        desktopTimer?.invalidate()
        if let musicOutsideMonitor { NSEvent.removeMonitor(musicOutsideMonitor) }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        renderRoom(in: dirtyRect)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if modifiers == [.command, .shift], event.charactersIgnoringModifiers?.lowercased() == "m" {
            toggleMusicCard()
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "v" {
            pasteFilesToDesktop()
            return true
        }
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "a" {
            selectedPaths = Set(itemBounds().keys)
            selectedPath = selectedPaths.sorted().first
            needsDisplay = true
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        photoEdit = nil
        photoEditCancelled = false
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKey()
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        selectionStart = nil
        selectionRect = nil
        fileDragStart = nil
        recordClickStart = nil
        if musicCard != nil {
            closeMusicCard()
            photoEditCancelled = true
            return
        }
        let clickedPath = path(at: point)
        if clickedPath == nil, recordBounds.contains(point) {
            recordClickStart = point
            recordWasDragged = false
            return
        }
        if clickedPath == nil, lampBounds.contains(point) {
            photoEditCancelled = true
            lampIsOn.toggle()
            soundPlayer.play(lampIsOn ? .lampOn : .lampOff)
            UserDefaults.standard.set(lampIsOn, forKey: lampStateKey)
            showMessage("台灯已\(lampIsOn ? "打开" : "关闭")")
            return
        }
        if clickedPath == nil, fireplaceBounds.contains(point) {
            photoEditCancelled = true
            fireplaceIsOn.toggle()
            soundPlayer.play(fireplaceIsOn ? .fireOn : .fireOff)
            UserDefaults.standard.set(fireplaceIsOn, forKey: fireplaceStateKey)
            showMessage("壁炉已\(fireplaceIsOn ? "点燃" : "关闭")")
            return
        }
        selectionBeforeDrag = event.modifierFlags.intersection([.command, .shift]).isEmpty ? [] : selectedPaths
        selectedPath = clickedPath
        if let clickedPath {
            if event.modifierFlags.contains(.command) {
                if selectedPaths.contains(clickedPath) {
                    selectedPaths.remove(clickedPath)
                } else {
                    selectedPaths.insert(clickedPath)
                }
            } else if event.modifierFlags.contains(.shift) {
                selectedPaths.insert(clickedPath)
            } else if !selectedPaths.contains(clickedPath) {
                selectedPaths = [clickedPath]
            }
        } else if !event.modifierFlags.contains(.command) && !event.modifierFlags.contains(.shift) {
            selectedPaths.removeAll()
        }
        if clickedPath == nil { selectionStart = point }
        if let clickedPath, selectedPaths.contains(clickedPath) { fileDragStart = point }
        if event.clickCount == 2, let selectedPath {
            NSWorkspace.shared.open(URL(fileURLWithPath: selectedPath))
        } else if event.modifierFlags.intersection([.option, .command, .shift]).isEmpty,
                  selectedPaths.count == 1,
                  let clickedPath, selectedPaths.contains(clickedPath),
                  let item = items.first(where: { $0.path == clickedPath && $0.kind == .photo }),
                  let frame = itemBounds()[clickedPath] {
            photoEdit = PhotoEdit(path: clickedPath, startPoint: point, startRect: frame,
                                  originalLayout: item.photoLayout,
                                  originalLayoutVersion: item.photoLayoutVersion,
                                  resizing: photoResizeHandle(in: frame).contains(point))
        }
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        if let start = recordClickStart {
            let point = convert(event.locationInWindow, from: nil)
            if hypot(point.x - start.x, point.y - start.y) > 5 { recordWasDragged = true }
            return
        }
        guard !photoEditCancelled else { return }
        let point = convert(event.locationInWindow, from: nil)
        if let start = selectionStart {
            updateMarquee(from: start, to: point)
            return
        }
        if let edit = photoEdit {
            updatePhotoEdit(edit, at: convert(event.locationInWindow, from: nil))
            return
        }
        guard let path = selectedPath, selectedPaths.contains(path), let start = fileDragStart,
              hypot(point.x - start.x, point.y - start.y) > 5 else { return }
        fileDragStart = nil
        hoveredShelfPath = nil
        let paths = selectedPaths.sorted()
        activeDragPaths = paths.filter { candidate in items.contains(where: { $0.path == candidate }) }
        let boundsByPath = itemBounds()
        let draggingItems = paths.map { selectedPath -> NSDraggingItem in
            let url = URL(fileURLWithPath: selectedPath)
            let isPresented = items.contains(where: { $0.path == selectedPath })
            let writer = DragPayload(url: url, presentationPath: isPresented ? selectedPath : nil)
            let draggingItem = NSDraggingItem(pasteboardWriter: writer)
            let destination = boundsByPath[selectedPath] ?? NSRect(origin: .zero, size: NSSize(width: 48, height: 48))
            draggingItem.setDraggingFrame(destination, contents: NSWorkspace.shared.icon(forFile: selectedPath))
            return draggingItem
        }
        beginDraggingSession(with: draggingItems, event: event, source: self)
    }

    func updatePhotoEdit(_ edit: PhotoEdit, at point: NSPoint) {
        guard let index = items.firstIndex(where: { $0.path == edit.path }),
              let frame = pictureFrame(for: items[index]) else { return }
        let delta = NSSize(width: point.x - edit.startPoint.x, height: point.y - edit.startPoint.y)
        var proposed = edit.startRect
        if edit.resizing {
            // Project mouse motion onto the frame diagonal to retain its aspect ratio.
            let aspect = frame.image.size.width / frame.image.size.height
            let heightChange = (delta.width * aspect + delta.height) / (aspect * aspect + 1)
            let maximumWidth = min(photoEditingBounds.maxX - proposed.minX,
                                   (photoEditingBounds.maxY - proposed.minY) * aspect)
            proposed.size.width = max(0, min(edit.startRect.width + heightChange * aspect, maximumWidth))
        } else {
            proposed.origin.x += delta.width
            proposed.origin.y += delta.height
        }
        let limited = Self.constrainedPhotoRect(proposed,
            aspect: frame.image.size.width / frame.image.size.height, within: photoEditingBounds)
        items[index].photoLayout = artworkCoordinates(limited)
        items[index].photoLayoutVersion = 2
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        selectionStart = nil
        selectionRect = nil
        fileDragStart = nil
        needsDisplay = true
        if recordClickStart != nil {
            let point = convert(event.locationInWindow, from: nil)
            recordClickStart = nil
            if !recordWasDragged, recordBounds.contains(point) { toggleMusicCard() }
            return
        }
        photoEditCancelled = false
        guard let edit = photoEdit else { return }
        photoEdit = nil
        if items.first(where: { $0.path == edit.path })?.photoLayout != edit.originalLayout {
            saveState()
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53, photoEdit != nil || musicCard != nil || selectionStart != nil {
            cancelOperation(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if selectionStart != nil {
            selectedPaths = selectionBeforeDrag
            selectedPath = selectedPaths.sorted().first
            selectionStart = nil
            selectionRect = nil
            needsDisplay = true
            return
        }
        if musicCard != nil { closeMusicCard(); return }
        guard let edit = photoEdit, let index = items.firstIndex(where: { $0.path == edit.path }) else { return }
        items[index].photoLayout = edit.originalLayout
        items[index].photoLayoutVersion = edit.originalLayoutVersion
        photoEdit = nil
        photoEditCancelled = true
        needsDisplay = true
    }

    override func rightMouseDown(with event: NSEvent) {
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKey()
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        selectedPath = path(at: point)
        closeMusicCard()
        guard let selectedPath else {
            selectedPaths.removeAll()
            needsDisplay = true
            showFinderDesktopMenu(with: event)
            return
        }
        if !selectedPaths.contains(selectedPath) { selectedPaths = [selectedPath] }
        needsDisplay = true
        let paths = selectedPaths.sorted()
        if let menu = presentationMenu(for: paths) {
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        } else {
            showFinderFileMenu(for: paths)
        }
    }

    func showFinderDesktopMenu(with event: NSEvent) {
        guard let window else { return }
        if !DesktopSystemIntegration.showFinderDesktopMenu(in: window, event: event) {
            DesktopSystemIntegration.requestAccessibility()
            showMessage("请在辅助功能中允许 Little Living，再次右键即可打开 Finder 系统菜单。")
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .withinApplication ? [.copy, .move] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        activeDragPaths.removeAll()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        sender.draggingPasteboard.availableType(from: [.fileURL]) == nil ? [] : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        let point = convert(sender.draggingLocation, from: nil)
        if folderTarget(at: point) != nil { return .move }
        if shelfBounds.contains(point) { return .copy }
        if photoBounds.contains(point), items.filter({ $0.kind == .photo }).count < 6 { return .copy }
        if sender.draggingPasteboard.string(forType: NSPasteboard.PasteboardType("local.desktoplivingroom.presentation")) != nil {
            return .move
        }
        return []
    }

    override func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool { true }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let point = convert(sender.draggingLocation, from: nil)
        guard let fileURLs = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [NSURL] else { return false }
        let urls = fileURLs.map { $0 as URL }

        if let folder = folderTarget(at: point) {
            return move(urls, into: folder)
        }

        let kind: DisplayKind
        if shelfBounds.contains(point) { kind = .shelf }
        else if photoBounds.contains(point) { kind = .photo }
        else {
            let sourcePaths = activeDragPaths
            if !sourcePaths.isEmpty {
                return removePresentations(for: Set(sourcePaths))
            }
            return false
        }
        return add(urls, as: kind)
    }

}

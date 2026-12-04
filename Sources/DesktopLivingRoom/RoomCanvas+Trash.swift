import AppKit

extension RoomCanvas {
    func drawTrash() {
        let base = trashBounds
        let size = NSSize(width: base.width * trashScale, height: base.height * trashScale)
        let destination = NSRect(x: base.midX - size.width / 2, y: base.maxY - size.height,
                                 width: size.width, height: size.height)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedRed: 0.20, green: 0.12, blue: 0.08, alpha: 0.3)
        shadow.shadowBlurRadius = 6
        shadow.shadowOffset = NSSize(width: 2, height: -3)
        shadow.set()
        trashImage?.draw(in: destination, from: .zero, operation: .sourceOver, fraction: 1,
                         respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
    }

    func setTrashHover(_ hovered: Bool) {
        guard trashIsHovered != hovered else { return }
        trashIsHovered = hovered
        trashScale = hovered ? 1.12 : 1
        needsDisplay = true
    }

    func restorePhotoLayout(_ edit: PhotoEdit) {
        guard let index = items.firstIndex(where: { $0.path == edit.path }) else { return }
        items[index].photoLayout = edit.originalLayout
        items[index].photoLayoutVersion = edit.originalLayoutVersion
        needsDisplay = true
    }

    @discardableResult
    func trash(_ urls: [URL]) -> Bool {
        func normalizedPath(_ path: String) -> String {
            let url = URL(fileURLWithPath: path).standardizedFileURL
            return url.deletingLastPathComponent().resolvingSymlinksInPath()
                .appendingPathComponent(url.lastPathComponent).path
        }
        let paths = Set(urls.filter(\.isFileURL).map { normalizedPath($0.path) })
        let represented = Set(items.map(\.path)).union(selectedPaths)
        let normalizedRepresentations = represented.map { (original: $0, normalized: normalizedPath($0)) }
        // Trash a selected folder once when its descendants are also selected.
        let roots = paths.filter { path in
            !paths.contains { parent in parent != path && path.hasPrefix(parent + "/") }
        }.sorted()
        var trashed: [String] = []
        var failures: [String] = []
        for path in roots {
            do {
                try FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                trashed.append(path)
            } catch {
                failures.append("\(URL(fileURLWithPath: path).lastPathComponent)：\(error.localizedDescription)")
            }
        }
        guard !trashed.isEmpty else {
            showMessage(failures.isEmpty ? "没有可移入废纸篓的文件" : "移入废纸篓失败：\(failures.joined(separator: "；"))")
            return false
        }
        let removed = Set(normalizedRepresentations.filter { item in
            trashed.contains { item.normalized == $0 || item.normalized.hasPrefix($0 + "/") }
        }.map(\.original))
        items.removeAll { removed.contains($0.path) }
        selectedPaths.subtract(removed)
        if let selectedPath, removed.contains(selectedPath) { self.selectedPath = selectedPaths.sorted().first }
        if let hoveredShelfPath, removed.contains(hoveredShelfPath) { self.hoveredShelfPath = nil }
        desktopThumbnails.removeAllObjects()
        do { try stateStore.save(items) }
        catch { failures.append("房间记录保存失败：\(error.localizedDescription)") }
        refreshDesktopFiles()
        soundPlayer.play(.trashDrop)
        let message = "已将 \(trashed.count) 项移入废纸篓"
        showMessage(failures.isEmpty ? message : message + "，部分操作失败：" + failures.joined(separator: "；"))
        return true
    }
}

import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

extension RoomCanvas {
    func loadState() {
        let savedItems: [DisplayItem]
        do { savedItems = try stateStore.load() }
        catch {
            showMessage("房间记录读取失败：\(error.localizedDescription)")
            return
        }
        var shelfCount = 0
        items = savedItems.filter { item in
            guard item.kind == .shelf else { return true }
            shelfCount += 1
            return shelfCount <= Self.shelfSlots.count
        }
        if items.count != savedItems.count { saveState() }
    }

    func refreshDesktopFiles() {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isHiddenKey]
        let files: [URL]
        do {
            files = try FileManager.default.contentsOfDirectory(
                at: desktopURL,
                includingPropertiesForKeys: Array(keys),
                options: [.skipsPackageDescendants]
            )
            desktopReadError = nil
        } catch {
            desktopReadError = "无法读取桌面，请检查系统设置中的桌面文件夹访问权限。\(error.localizedDescription)"
            needsDisplay = true
            return
        }
        desktopFiles = files.filter { url in
            guard !url.lastPathComponent.hasPrefix("."),
                  let values = try? url.resourceValues(forKeys: keys),
                  values.isHidden != true else { return false }
            return values.isDirectory == true || values.isRegularFile == true
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
            .map { desktopURL.appendingPathComponent($0.lastPathComponent) }

        let existingPaths = Set(desktopFiles.map(\.path))
        let stalePaths = items.map(\.path).filter { path in
            let url = URL(fileURLWithPath: path).standardizedFileURL
            return url.deletingLastPathComponent() == desktopURL.standardizedFileURL && !existingPaths.contains(url.path)
        }
        if !stalePaths.isEmpty {
            items.removeAll { stalePaths.contains($0.path) }
            saveState()
        }
        if !items.contains(where: { $0.path == hoveredShelfPath && $0.kind == .shelf }) {
            hoveredShelfPath = nil
        }
        let displayedPaths = Set(desktopFiles.map(\.path)).union(items.map(\.path))
        selectedPaths.formIntersection(displayedPaths)
        if let path = selectedPath, !selectedPaths.contains(path) { selectedPath = selectedPaths.sorted().first }
        needsDisplay = true
    }

    func saveState() {
        do {
            try stateStore.save(items)
        } catch {
            showMessage("保存失败：\(error.localizedDescription)")
        }
    }

    func add(_ urls: [URL], as kind: DisplayKind) -> Bool {
        var alreadyShown = Set(items.map(\.path))
        var accepted = 0
        let shelfCapacity = Self.shelfSlots.count
        for url in urls where !alreadyShown.contains(url.path) {
            if kind == .photo {
                guard isImage(url) else { continue }
                guard items.filter({ $0.kind == .photo }).count < 6 else { break }
            } else {
                guard items.filter({ $0.kind == .shelf }).count < shelfCapacity else { break }
            }
            let styleCount = kind == .photo ? frameImages.count : bookImages.count
            items.append(DisplayItem(path: url.path, kind: kind, style: Int.random(in: 0..<max(styleCount, 1))))
            alreadyShown.insert(url.path)
            accepted += 1
        }
        guard accepted > 0 else {
            showMessage(kind == .photo ? "照片墙已满，或没有可添加的图片" : "这些项目已经在房间里展示")
            return false
        }
        saveState()
        needsDisplay = true
        soundPlayer.play(kind == .shelf ? .shelfPlaced : .photoPlaced)
        if kind == .shelf, items.filter({ $0.kind == .shelf }).count >= shelfCapacity {
            showMessage("书架已放满，已添加 \(accepted) 项，其余文件留在桌面")
        } else {
            showMessage("已添加 \(accepted) 项，原文件仍保留在原位置")
        }
        return true
    }

    func isImage(_ url: URL) -> Bool {
        ["png", "jpg", "jpeg", "heic", "tif", "tiff", "gif", "bmp", "webp"].contains(url.pathExtension.lowercased())
    }

    @objc func pasteFilesToDesktop() {
        let pasteboard = NSPasteboard.general
        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [NSURL]
        var urls = fileURLs?.map { $0 as URL } ?? []
        if urls.isEmpty,
           let paths = pasteboard.propertyList(forType: NSPasteboard.PasteboardType("NSFilenamesPboardType")) as? [String] {
            urls = paths.map { URL(fileURLWithPath: $0) }
        }
        guard !urls.isEmpty else {
            showMessage("剪贴板中没有文件，请先在 Finder 中复制文件")
            return
        }
        var copiedURLs: [URL] = []
        var failures: [String] = []
        for source in urls {
            do {
                copiedURLs.append(try Self.copyFile(source, into: desktopURL))
            } catch {
                failures.append("\(source.lastPathComponent)：\(error.localizedDescription)")
            }
        }
        refreshDesktopFiles()
        selectedPaths = Set(copiedURLs.map(\.path))
        selectedPath = copiedURLs.first?.path
        if failures.isEmpty {
            showMessage("已粘贴 \(copiedURLs.count) 项到桌面")
        } else {
            let alert = NSAlert()
            alert.messageText = "已粘贴 \(copiedURLs.count) 项，\(failures.count) 项失败"
            alert.informativeText = failures.joined(separator: "\n")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }

    // Stage each copy before publishing it, so refreshes only see complete files.
    static func copyFile(_ source: URL, into directory: URL) throws -> URL {
        let manager = FileManager.default
        let sourcePath = source.resolvingSymlinksInPath().standardizedFileURL.path
        let directoryPath = directory.resolvingSymlinksInPath().standardizedFileURL.path
        guard directoryPath != sourcePath, !directoryPath.hasPrefix(sourcePath + "/") else {
            throw NSError(domain: "DesktopLivingRoom", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "目标文件夹位于来源内部，无法粘贴"
            ])
        }
        let stagingDirectory = directory.appendingPathComponent(".desktop-livingroom-paste-" + UUID().uuidString)
        try manager.createDirectory(at: stagingDirectory, withIntermediateDirectories: false)
        defer { try? manager.removeItem(at: stagingDirectory) }
        let stagedFile = stagingDirectory.appendingPathComponent(source.lastPathComponent)
        try manager.copyItem(at: source, to: stagedFile)

        var suffix = 0
        while true {
            let name: String
            if suffix == 0 {
                name = source.lastPathComponent
            } else {
                let stem = source.deletingPathExtension().lastPathComponent
                let copySuffix = suffix == 1 ? " 副本" : " 副本 \(suffix)"
                let fileExtension = source.pathExtension.isEmpty ? "" : "." + source.pathExtension
                name = stem + copySuffix + fileExtension
            }
            let destination = directory.appendingPathComponent(name)
            do {
                try manager.moveItem(at: stagedFile, to: destination)
                return destination
            } catch CocoaError.fileWriteFileExists {
                suffix += 1
            }
        }
    }

    func importItems(as kind: DisplayKind) {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = kind == .shelf
        panel.prompt = kind == .photo ? "添加到照片墙" : "添加到书架"
        if kind == .photo { panel.allowedContentTypes = [.image] }
        guard panel.runModal() == .OK else { return }
        _ = add(panel.urls, as: kind)
    }

    func folderTarget(at point: NSPoint) -> URL? {
        for item in items where item.kind == .shelf {
            let url = URL(fileURLWithPath: item.path)
            guard (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true,
                  let destination = itemBounds()[item.path], destination.contains(point) else { continue }
            return url
        }
        return nil
    }

    func move(_ sources: [URL], into folder: URL) -> Bool {
        var allSucceeded = true
        var removedShelfItem = false
        var removedPhotoItem = false
        for source in sources {
            let destination = folder.appendingPathComponent(source.lastPathComponent)
            guard !FileManager.default.fileExists(atPath: destination.path) else {
                allSucceeded = false
                showMessage("同名项目已存在，未覆盖：\(source.lastPathComponent)")
                continue
            }
            do {
                try FileManager.default.moveItem(at: source, to: destination)
                if let item = items.first(where: { $0.path == source.path }) {
                    removedShelfItem = removedShelfItem || item.kind == .shelf
                    removedPhotoItem = removedPhotoItem || item.kind == .photo
                }
                items.removeAll { $0.path == source.path }
            } catch {
                allSucceeded = false
                showMessage("移动失败，原展示已保留：\(source.lastPathComponent)")
            }
        }
        saveState()
        refreshDesktopFiles()
        if removedShelfItem { soundPlayer.play(.shelfRemoved) }
        if removedPhotoItem { soundPlayer.play(.photoRemoved) }
        if allSucceeded { showMessage("已移动到 \(folder.lastPathComponent)") }
        return allSucceeded
    }}

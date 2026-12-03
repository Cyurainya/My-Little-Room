import AppKit

extension RoomCanvas {
    func presentationMenu(for paths: [String]) -> NSMenu? {
        let selected = Set(paths)
        let displayed = items.filter { selected.contains($0.path) }
        guard !displayed.isEmpty else { return nil }

        let menu = NSMenu()
        for kind in [DisplayKind.shelf, .photo] {
            let matchingPaths = displayed.filter { $0.kind == kind }.map(\.path)
            guard !matchingPaths.isEmpty else { continue }
            let title = kind == .shelf ? "移出书架" : "移出照片墙"
            let entry = NSMenuItem(title: title, action: #selector(removePresentationFromMenu(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = matchingPaths
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        let finder = NSMenuItem(title: "Finder 系统菜单…", action: #selector(showFinderMenuFromMenu(_:)), keyEquivalent: "")
        finder.target = self
        finder.representedObject = paths
        menu.addItem(finder)
        return menu
    }

    @objc private func removePresentationFromMenu(_ sender: NSMenuItem) {
        guard let paths = sender.representedObject as? [String] else { return }
        _ = removePresentations(for: Set(paths))
    }

    @objc private func showFinderMenuFromMenu(_ sender: NSMenuItem) {
        guard let paths = sender.representedObject as? [String] else { return }
        // Wait for the room menu to close before Finder begins tracking its menu.
        DispatchQueue.main.async { [weak self] in self?.showFinderFileMenu(for: paths) }
    }

    func showFinderFileMenu(for paths: [String]) {
        DesktopSystemIntegration.showFinderFileMenu(for: paths.map { URL(fileURLWithPath: $0) }) { [weak self] error in
            if let error { self?.showMessage(error) }
        }
    }

    @discardableResult
    func removePresentations(for paths: Set<String>) -> Bool {
        let removedKinds = Set(items.filter { paths.contains($0.path) }.map(\DisplayItem.kind))
        let remaining = items.filter { !paths.contains($0.path) }
        let removedCount = items.count - remaining.count
        guard removedCount > 0 else { return false }
        do {
            try stateStore.save(remaining)
        } catch {
            showMessage("移出失败：\(error.localizedDescription)")
            return false
        }
        items = remaining
        refreshDesktopFiles()
        if removedKinds.contains(.shelf) { soundPlayer.play(.shelfRemoved) }
        if removedKinds.contains(.photo) { soundPlayer.play(.photoRemoved) }
        showMessage("已移出 \(removedCount) 项")
        return true
    }
}

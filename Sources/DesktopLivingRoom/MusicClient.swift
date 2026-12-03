import AppKit
import ApplicationServices

struct MusicSnapshot {
    var title: String?
    var artist: String?
    var isPlaying: Bool?
    var message: String?
    var needsPermission = false
    var canControl = false
}

enum MusicCommand {
    case toggle, previous, next, pause

    var labels: Set<String> {
        switch self {
        case .toggle: return ["播放/暂停", "播放／暂停", "播放或暂停", "播放", "暂停", "Play/Pause", "Play", "Pause"]
        case .previous: return ["上一首", "上一曲", "上一个", "Previous", "Previous Track"]
        case .next: return ["下一首", "下一曲", "下一个", "Next", "Next Track"]
        case .pause: return ["暂停", "Pause"]
        }
    }
}

// All reads and commands target NetEase's own accessibility tree.
// A missing field stays unknown instead of retaining an earlier observation.
final class MusicClient {
    static let bundleIdentifier = "com.netease.163music"
    private let queue = DispatchQueue(label: "local.desktoplivingroom.music", qos: .userInitiated)

    func read(completion: @escaping (MusicSnapshot) -> Void) {
        queue.async {
            let result = Self.readCurrentState()
            DispatchQueue.main.async { completion(result) }
        }
    }

    func perform(_ command: MusicCommand, completion: @escaping (MusicSnapshot) -> Void) {
        queue.async {
            guard AXIsProcessTrusted() else {
                DispatchQueue.main.async { completion(Self.permissionState) }
                return
            }
            guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleIdentifier).first else {
                DispatchQueue.main.async { completion(MusicSnapshot(message: "网易云音乐尚未打开")) }
                return
            }
            let app = AXUIElementCreateApplication(running.processIdentifier)
            AXUIElementSetMessagingTimeout(app, 0.15)
            let nodes = Self.collectNodes(from: app)
            guard let control = Self.control(for: command, in: nodes),
                  AXUIElementPerformAction(control.element, kAXPressAction as CFString) == .success else {
                DispatchQueue.main.async {
                    completion(MusicSnapshot(message: "当前客户端未提供可操作的播放控件，请打开网易云音乐窗口后重试。"))
                }
                return
            }
            // State is read again by the card's timer after the client applies the command.
            DispatchQueue.main.async { completion(MusicSnapshot(message: "正在读取客户端播放状态…")) }
        }
    }

    static func requestPermission() {
        DesktopSystemIntegration.requestAccessibility()
    }

    static func openApplication(completion: @escaping (String?) -> Void) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            completion("未找到网易云音乐，请先安装 Mac 客户端。")
            return
        }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, error in
            DispatchQueue.main.async { completion(error.map { "打开失败：\($0.localizedDescription)" }) }
        }
    }

    private static var permissionState: MusicSnapshot {
        MusicSnapshot(message: "系统尚未授权当前运行版本。若开关已打开，请在辅助功能中移除旧条目，重新添加当前应用。", needsPermission: true)
    }

    private struct Node {
        let element: AXUIElement
        let role: String
        let title: String
        let description: String
        let value: String
        let identifier: String
        let rect: NSRect?
        let inMenu: Bool
        let enabled: Bool

        var labels: [String] { [title, description, value].filter { !$0.isEmpty } }
        var text: String { value.isEmpty ? title : value }
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func text(_ element: AXUIElement, _ key: String) -> String {
        (attribute(element, key) as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func frame(_ element: AXUIElement) -> NSRect? {
        guard let rawPosition = attribute(element, kAXPositionAttribute),
              let rawSize = attribute(element, kAXSizeAttribute),
              CFGetTypeID(rawPosition) == AXValueGetTypeID(), CFGetTypeID(rawSize) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(rawPosition as! AXValue, .cgPoint, &point),
              AXValueGetValue(rawSize as! AXValue, .cgSize, &size) else { return nil }
        return NSRect(origin: point, size: size)
    }

    private static func collectNodes(from app: AXUIElement) -> [Node] {
        // Chromium clients expose their web controls after this accessibility flag.
        AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        AXUIElementSetAttributeValue(app, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
        var nodes: [Node] = []
        let deadline = Date().addingTimeInterval(1.0)
        func visit(_ element: AXUIElement, depth: Int, inMenu: Bool) {
            guard depth < 20, nodes.count < 1800, Date() < deadline else { return }
            let role = text(element, kAXRoleAttribute)
            let menu = inMenu || role == kAXMenuBarRole || role == kAXMenuRole
            nodes.append(Node(element: element, role: role, title: text(element, kAXTitleAttribute),
                              description: text(element, kAXDescriptionAttribute), value: text(element, kAXValueAttribute),
                              identifier: text(element, kAXIdentifierAttribute), rect: frame(element), inMenu: menu,
                              enabled: attribute(element, kAXEnabledAttribute) as? Bool ?? true))
            let children = attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? []
            for child in children { visit(child, depth: depth + 1, inMenu: menu) }
        }
        // Menus are visited first so large playlists cannot crowd out transport controls.
        if let rawMenu = attribute(app, kAXMenuBarAttribute), CFGetTypeID(rawMenu) == AXUIElementGetTypeID() {
            let menuBar = rawMenu as! AXUIElement
            let menus = attribute(menuBar, kAXChildrenAttribute) as? [AXUIElement] ?? []
            for menu in menus where ["控制", "Controls", "Control", "Playback"].contains(text(menu, kAXTitleAttribute)) {
                visit(menu, depth: 0, inMenu: true)
            }
        }
        for window in attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
            visit(window, depth: 0, inMenu: false)
        }
        return nodes
    }

    private static func control(for command: MusicCommand, in nodes: [Node]) -> Node? {
        let matching = nodes.filter { node in
            node.enabled && (node.role == kAXMenuItemRole || node.role == kAXButtonRole || node.role == "AXLink") &&
                node.labels.contains { label in
                    command.labels.contains { candidate in
                        label.caseInsensitiveCompare(candidate) == .orderedSame ||
                            label.localizedCaseInsensitiveContains(candidate) ||
                            candidate.localizedCaseInsensitiveContains(label)
                    }
                }
        }
        return matching.first(where: \.inMenu) ?? matching.first(where: { node in
            guard let rect = node.rect else { return false }
            return nodes.contains { window in
                guard window.role == kAXWindowRole, let frame = window.rect else { return false }
                return rect.midY > frame.maxY - 125 && frame.contains(NSPoint(x: rect.midX, y: rect.midY))
            }
        })
    }

    private static func playbackStateControl(in nodes: [Node]) -> Node? {
        let candidates = nodes.filter { node in
            guard node.enabled, (node.role == kAXButtonRole || node.role == kAXMenuItemRole || node.role == "AXLink") else { return false }
            return node.labels.contains { label in
                let value = label.lowercased()
                let isPause = (value.contains("暂停") && (!value.contains("播放") || value.contains("暂停播放"))) || value == "pause" || value == "pause playback"
                let isPlay = (value.contains("播放") && (!value.contains("暂停") || value.contains("继续播放"))) || value == "play" || value == "playback"
                return isPause || isPlay
            }
        }
        return candidates.first { node in
            guard let rect = node.rect else { return false }
            return nodes.contains { window in
                guard window.role == kAXWindowRole, let frame = window.rect else { return false }
                return rect.midY > frame.maxY - 150 && frame.contains(NSPoint(x: rect.midX, y: rect.midY))
            }
        } ?? candidates.first(where: { !$0.inMenu }) ?? candidates.first
    }

    private static func readCurrentState() -> MusicSnapshot {
        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) != nil else {
            return MusicSnapshot(message: "未找到网易云音乐，请先安装 Mac 客户端。")
        }
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first else {
            return MusicSnapshot(message: "网易云音乐尚未打开")
        }
        guard AXIsProcessTrusted() else { return permissionState }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.15)
        let nodes = collectNodes(from: app)
        let toggle = control(for: .toggle, in: nodes)
        let stateControl = playbackStateControl(in: nodes) ?? toggle
        var result = MusicSnapshot(canControl: toggle != nil)
        let toggleLabels = stateControl?.labels.map { $0.lowercased() } ?? []
        let pauseLabel = toggleLabels.contains { label in
            (label.contains("暂停") && (!label.contains("播放") || label.contains("暂停播放"))) || label == "pause" || label == "pause playback"
        }
        let playLabel = toggleLabels.contains { label in
            (label.contains("播放") && (!label.contains("暂停") || label.contains("继续播放"))) || label == "play" || label == "playback"
        }
        if pauseLabel { result.isPlaying = true }
        else if playLabel { result.isPlaying = false }

        let textNodes = nodes.filter { !$0.inMenu && [kAXStaticTextRole, "AXLink"].contains($0.role) && !$0.text.isEmpty }
        if result.isPlaying == nil {
            let playbackText = textNodes.map { $0.text.lowercased() }
            if playbackText.contains(where: { $0.contains("正在播放") || $0 == "playing" }) {
                result.isPlaying = true
            } else if playbackText.contains(where: { $0.contains("已暂停") || $0 == "paused" }) {
                result.isPlaying = false
            }
        }
        result.title = textNodes.first { ["song-name", "track-title", "playing-title", "player-song-name"].contains($0.identifier) }?.text
        result.artist = textNodes.first { ["artist-name", "track-artist", "playing-artist", "player-artist-name"].contains($0.identifier) }?.text

        // Only the current-player footer is eligible, never the playlist's song rows.
        if result.title == nil || result.artist == nil,
           let window = nodes.first(where: { $0.role == kAXWindowRole && ($0.rect?.width ?? 0) > 600 })?.rect {
            let footerTexts = textNodes.filter { node in
                guard let rect = node.rect else { return false }
                return rect.midY > window.maxY - 100 && rect.midY < window.maxY &&
                    rect.minX >= window.minX + 65 && rect.maxX < window.minX + window.width * 0.40 &&
                    !["VIP", "喜欢", "收藏", "评论"].contains(node.text) && node.text.count > 1
            }.sorted { left, right in
                guard let a = left.rect, let b = right.rect else { return false }
                return abs(a.minY - b.minY) > 8 ? a.minY < b.minY : a.minX < b.minX
            }
            var distinct: [Node] = []
            for node in footerTexts where !distinct.contains(where: { $0.text == node.text }) { distinct.append(node) }
            if distinct.count == 2, let first = distinct.first?.rect, let second = distinct.last?.rect,
               second.midY - first.midY > 8 {
                result.title = distinct[0].text
                result.artist = distinct[1].text
            }
        }
        if result.isPlaying == nil {
            result.message = "播放状态暂时无法读取，请打开网易云音乐窗口后重试。"
        } else if result.title == nil || result.artist == nil {
            result.message = "播放控制已连接，可在网易云中选择歌曲。"
        }
        return result
    }
}

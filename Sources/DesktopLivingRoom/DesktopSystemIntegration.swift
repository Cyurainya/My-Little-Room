import AppKit
import ApplicationServices

enum DesktopSystemIntegration {
    private static let finderQueue = DispatchQueue(label: "local.desktoplivingroom.finder", qos: .userInitiated)

    static func showFinderFileMenu(for urls: [URL], completion: @escaping (String?) -> Void) {
        guard AXIsProcessTrusted() else {
            requestAccessibility()
            completion("请在辅助功能中允许 Little Living，再次右键即可打开 Finder 原生文件菜单。")
            return
        }
        guard !urls.isEmpty,
              let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else {
            completion("Finder 尚未就绪，请稍后重试。")
            return
        }
        locateFinderSelection(urls, finder: finder, attempt: 0, completion: completion)
    }

    private static func locateFinderSelection(_ urls: [URL], finder: NSRunningApplication,
                                              attempt: Int, completion: @escaping (String?) -> Void) {
        finderQueue.async {
            let app = AXUIElementCreateApplication(finder.processIdentifier)
            AXUIElementSetMessagingTimeout(app, 0.3)
            let selection = FinderFileSelection.find(in: app, urls: urls)
            DispatchQueue.main.async {
                if let selection {
                    finder.activate()
                    // Finder must finish activating before it can track its context menu.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        finderQueue.async {
                            let result = selection.showMenu()
                            DispatchQueue.main.async {
                                completion(result ? nil : "Finder 无法显示所选文件的菜单，请稍后重试。")
                            }
                        }
                    }
                } else if attempt < 8 {
                    // Items imported from other folders need their source folder visible in Finder.
                    if attempt == 0 { NSWorkspace.shared.activateFileViewerSelecting(urls) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        locateFinderSelection(urls, finder: finder, attempt: attempt + 1, completion: completion)
                    }
                } else {
                    completion("Finder 尚未找到全部所选文件，请确认原文件仍存在后重试。")
                }
            }
        }
    }

    static func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    static func showFinderDesktopMenu(in window: NSWindow, event: NSEvent) -> Bool {
        guard AXIsProcessTrusted() else { return false }
        guard let original = event.cgEvent,
              let down = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown,
                                 mouseCursorPosition: original.location, mouseButton: .right),
              let up = CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp,
                               mouseCursorPosition: original.location, mouseButton: .right) else { return false }
        // Let the replayed click reach Finder underneath the room window.
        window.ignoresMouseEvents = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { window.ignoresMouseEvents = false }
        }
        return true
    }
}

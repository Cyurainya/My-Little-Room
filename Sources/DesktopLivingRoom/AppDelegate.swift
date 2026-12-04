import AppKit
import Foundation
import UniformTypeIdentifiers
import ApplicationServices

final class RoomWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow?
    var room: RoomCanvas?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let panel = RoomWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false, screen: screen)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        let canvas = RoomCanvas(frame: NSRect(origin: .zero, size: screen.frame.size))
        panel.contentView = canvas
        panel.orderFrontRegardless()
        window = panel
        room = canvas

        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.statusItem = statusItem
        statusItem.button?.image = NSImage(systemSymbolName: "house.fill", accessibilityDescription: "Little Living")
        let menu = NSMenu()
        menu.addItem(withTitle: "添加文件到书架…", action: #selector(importShelf), keyEquivalent: "").target = self
        menu.addItem(withTitle: "添加图片到照片墙…", action: #selector(importPhotos), keyEquivalent: "").target = self
        menu.addItem(withTitle: "粘贴文件到桌面", action: #selector(pasteFiles), keyEquivalent: "v").target = self
        menu.addItem(withTitle: "授权音乐控制与系统右键…", action: #selector(authorizeSystemAccess), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "隐藏房间", action: #selector(hideRoom), keyEquivalent: "h").target = self
        menu.addItem(withTitle: "显示房间", action: #selector(showRoom), keyEquivalent: "").target = self
        menu.addItem(withTitle: "退出 Little Living", action: #selector(quit), keyEquivalent: "q").target = self
        statusItem.menu = menu

        let mainMenu = NSMenu()
        let applicationMenu = NSMenuItem()
        applicationMenu.submenu = menu.copy() as? NSMenu
        mainMenu.addItem(applicationMenu)
        NSApp.mainMenu = mainMenu
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showRoom()
        return true
    }

    @objc func importShelf() { room?.importItems(as: .shelf) }
    @objc func importPhotos() { room?.importItems(as: .photo) }
    @objc func pasteFiles() { room?.pasteFilesToDesktop() }
    @objc func authorizeSystemAccess() { DesktopSystemIntegration.requestAccessibility() }
    @objc func hideRoom() {
        room?.closeMusicCard()
        window?.orderOut(nil)
        room?.updateRecordPlayback()
        room?.updateRoomEffects()
    }
    @objc func showRoom() {
        window?.orderFrontRegardless()
        room?.refreshRecordPlayback()
        room?.updateRoomEffects()
    }
    @objc func quit() { NSApp.terminate(nil) }
}

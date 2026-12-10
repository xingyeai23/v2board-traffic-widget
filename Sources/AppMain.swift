import AppKit
import SwiftUI
import WebKit

@available(macOS 26.0, *)
@main
struct TrafficWidgetApp {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@available(macOS 26.0, *)
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var widgetWindow: KeyableWindow!
    private var hostingController: NSHostingController<LiquidGlassWidgetView>!
    private var webWindow: NSWindow?
    private var statusItem: NSStatusItem!
    private let fetcher = TrafficFetcher()
    private var isAlwaysOnTop = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        LocalSnapshotServer.shared.start()
        fetcher.onSyncSuccess = { [weak self] in self?.webWindow?.orderOut(nil) }
        setupStatusItem()
        setupWidgetWindow()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()
        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "复制", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        NSApp.mainMenu = mainMenu
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        fetcher.refresh()
        NSApp.activate(ignoringOtherApps: true)
        widgetWindow.makeKeyAndOrderFront(nil)
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "antenna.radiowaves.left.and.right", accessibilityDescription: "流量统计")
        }
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "显示 / 隐藏主窗口", action: #selector(toggleWidgetVisibility), keyEquivalent: "w"))
        menu.addItem(NSMenuItem(title: "立即刷新流量", action: #selector(refreshNow), keyEquivalent: "r"))
        menu.addItem(NSMenuItem(title: "打开面板网页 / 验证", action: #selector(openWebWindowMenu), keyEquivalent: "o"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "切换窗口置顶", action: #selector(togglePinMode), keyEquivalent: "p"))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    private func setupWidgetWindow() {
        hostingController = NSHostingController(rootView: makeRootView())
        hostingController.sizingOptions = [.preferredContentSize]

        let savedX = UserDefaults.standard.object(forKey: "widget_x") as? CGFloat
        let savedY = UserDefaults.standard.object(forKey: "widget_y") as? CGFloat
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let defaultX = screenFrame.maxX - 390
        let defaultY = screenFrame.maxY - 520

        widgetWindow = KeyableWindow(
            contentRect: NSRect(x: savedX ?? defaultX, y: savedY ?? defaultY, width: 368, height: 480),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        widgetWindow.isOpaque = false
        widgetWindow.backgroundColor = .clear
        widgetWindow.hasShadow = false
        widgetWindow.collectionBehavior = [.moveToActiveSpace]
        widgetWindow.contentViewController = hostingController

        applyWindowLevel()
        NSApp.activate(ignoringOtherApps: true)
        widgetWindow.makeKeyAndOrderFront(nil)

        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: widgetWindow, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let frame = self?.widgetWindow.frame else { return }
                UserDefaults.standard.set(frame.origin.x, forKey: "widget_x")
                UserDefaults.standard.set(frame.origin.y, forKey: "widget_y")
            }
        }
    }

    private func makeRootView() -> LiquidGlassWidgetView {
        LiquidGlassWidgetView(
            fetcher: fetcher,
            onOpenWebView: { [weak self] in self?.openWebWindow(reload: true) },
            onTogglePinMode: { [weak self] in self?.togglePinMode() },
            onClose: { [weak self] in self?.widgetWindow.orderOut(nil) },
            isPinnedToDesktop: isAlwaysOnTop
        )
    }

    private func applyWindowLevel() {
        widgetWindow.level = isAlwaysOnTop ? .floating : .normal
        hostingController.rootView = makeRootView()
    }

    @objc private func toggleWidgetVisibility() {
        if widgetWindow.isVisible { widgetWindow.orderOut(nil) }
        else { NSApp.activate(ignoringOtherApps: true); widgetWindow.makeKeyAndOrderFront(nil) }
    }

    @objc private func refreshNow() { fetcher.refresh() }
    @objc private func togglePinMode() { isAlwaysOnTop.toggle(); applyWindowLevel() }
    @objc private func openWebWindowMenu() { openWebWindow(reload: true) }

    private func openWebWindow(reload: Bool) {
        if webWindow == nil {
            let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 700), styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
            win.title = "面板登录与验证"
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            win.contentView = fetcher.webView
            webWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        webWindow?.makeKeyAndOrderFront(nil)
        if reload { fetcher.forceReloadForChallenge() }
    }

    func windowWillClose(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win == webWindow { fetcher.refresh() }
    }

    @objc private func quitApp() { NSApp.terminate(nil) }
}

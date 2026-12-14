import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class TypeXDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private var status: NSStatusItem?
    private var window: NSWindow!
    private var model: Session!
    private var keys: HotKey!
    private var hud: NotchPanel!
    private var blocked = false
    private var check: Timer?
    private var testing: Bool { CommandLine.arguments.contains("--offline-launch-test") }

    func applicationDidFinishLaunching(_ notification: Notification) {
        hud = NotchPanel()
        model = Session(preview: testing)
        keys = HotKey()
        makeMenu()
        keys.didToggle = { [weak self] in self?.model.toggle() }
        keys.didCancel = { [weak self] in self?.model.cancel() }
        model.onOpen = { [weak self] in self?.show($0) }
        model.onBindingChange = { [weak self] in self?.refreshBinding() }
        model.onNotchPreview = { [weak self] in
            guard let self else { return }
            hud.preview(for: model)
        }
        model.onStatus = { [weak self] stage, note in
            guard let self else { return }
            keys.escapeEnabled(stage != .idle && stage != .inserting)
            hud.display(model, note)
            status?.button?.image = NSImage(
                systemSymbolName: stage == .recording ? "record.circle.fill" : "waveform",
                accessibilityDescription: "TypeX")
            if note != nil && model.message != nil && !model.prefs.notch { show(.speak) }
        }
        window = Self.window(
            model: model, quit: { NSApp.terminate(nil) }, retry: { [weak self] in self?.refreshBinding() })
        window.delegate = self
        if testing {
            print(
                "TypeX isolated host ready. Window:", Int(window.frame.width), Int(window.frame.height),
                "history:", model.entries.count)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { NSApp.terminate(nil) }
            return
        }
        refreshBinding()
        check = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.blocked != self.shouldYield && !self.model.busy { self.refreshBinding() }
                if self.window.isKeyWindow && !self.model.busy { self.model.reloadPermissions() }
            }
        }
        if CommandLine.arguments.contains("--hidden")
            || ProcessInfo.processInfo.environment["TYPEX_BACKGROUND"] == "1"
        {
            return
        }
        show(.speak)
    }

    static func window(model: Session, quit: @escaping () -> Void, retry: @escaping () -> Void) -> NSWindow {
        let available = (NSScreen.main?.visibleFrame.height ?? 860) - 24
        let targetHeight: CGFloat = model.micAllowed && model.axAllowed ? 584 : 748
        let panel = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 818, height: min(available, targetHeight)),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: false)
        panel.title = "TypeX"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.titlebarSeparatorStyle = .none
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.isRestorable = false
        panel.minSize = NSSize(width: 735, height: 530)
        let host = NSHostingView(rootView: MainScreen(model: model, quit: quit, retry: retry))
        host.sizingOptions = []
        panel.contentView = host
        panel.center()
        return panel
    }

    private func makeMenu() {
        let bar = NSMenu()
        let app = NSMenu()
        app.addItem(
            withTitle: "关于 TypeX", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
            keyEquivalent: "")
        app.addItem(.separator())
        app.addItem(withTitle: "隐藏 TypeX", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(withTitle: "退出 TypeX", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let item = NSMenuItem()
        item.submenu = app
        bar.addItem(item)
        let edit = NSMenu(title: "编辑")
        for (name, key, action) in [
            ("撤销", "z", "undo:"), ("剪切", "x", "cut:"), ("复制", "c", "copy:"), ("粘贴", "v", "paste:"),
            ("全选", "a", "selectAll:"),
        ] {
            edit.addItem(withTitle: name, action: Selector(action), keyEquivalent: key)
        }
        let editor = NSMenuItem()
        editor.submenu = edit
        bar.addItem(editor)
        let win = NSMenu(title: "窗口")
        win.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        let witem = NSMenuItem()
        witem.submenu = win
        bar.addItem(witem)
        NSApp.mainMenu = bar
    }

    private var shouldYield: Bool {
        guard model.prefs.shortcut == Shortcut() else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: "com.typewhisper.mac").isEmpty
    }

    private func refreshBinding() {
        if model.prefs.menuBar && status == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.toolTip = "TypeX"
            item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "TypeX")
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            status = item
        } else if !model.prefs.menuBar, let item = status {
            NSStatusBar.system.removeStatusItem(item)
            status = nil
        }
        blocked = shouldYield
        if blocked {
            keys.unbind()
            model.hotkeyIssue = "原版听写正在使用 ⌘.，退出原版后将自动启用。"
        } else {
            model.hotkeyIssue = keys.register(model.prefs.shortcut) ? nil : "快捷键已被占用，请换一个组合。"
        }
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func line(_ title: String, _ action: Selector) {
            let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
            item.target = self
        }
        line("打开 TypeX", #selector(openWindow))
        if !model.busy || model.stage == .recording { line(model.busy ? "结束听写" : "开始听写", #selector(dictate)) }
        if model.busy { line("取消本次", #selector(cancelCurrent)) }
        menu.addItem(.separator())
        line("历史记录", #selector(history))
        line("偏好设置", #selector(preferences))
        menu.addItem(.separator())
        line("退出 TypeX", #selector(quit))
    }
    @objc private func openWindow() { show(.speak) }
    @objc private func dictate() { model.toggle() }
    @objc private func cancelCurrent() { model.cancel() }
    @objc private func history() { show(.library) }
    @objc private func preferences() { show(.options) }
    @objc private func quit() { NSApp.terminate(nil) }
    func show(_ page: Page) {
        guard window != nil else { return }
        model.page = page
        model.reloadPermissions()
        NSApp.setActivationPolicy(.regular)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !testing { show(model?.page ?? .speak) }
        return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if model?.stage == .inserting {
            Task {
                while self.model.stage == .inserting { try? await Task.sleep(for: .milliseconds(35)) }
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) {
        check?.invalidate()
        keys?.close()
        model?.cancel()
    }
}

#if !TYPEX_TEST
    @main enum TypeX {
        @MainActor static func main() {
            let args = CommandLine.arguments
            if args.count == 2 && args[1] == "--import-existing-once" {
                do { try Bootstrap.adopt() } catch {
                    print(error.localizedDescription)
                    exit(1)
                }
                return
            }
            if args.count == 2 && args[1] == "--check-local" {
                do {
                    let p = try Preferences.load(at: Preferences.home)
                    let h = try History(at: Preferences.home)
                    print(
                        "TypeX local installation", Bundle.main.bundleIdentifier ?? "?", "key present",
                        Vault.exists(), "history", try h.list().count,
                        "shortcut", p.shortcut.display, "ASR", p.speechModel, "polish", p.writingModel, "AX",
                        p.useWindow)
                } catch {
                    print("Local validation failed")
                    exit(2)
                }
                return
            }
            let app = NSApplication.shared
            if let id = Bundle.main.bundleIdentifier, !args.contains("--offline-launch-test"),
                let other = NSRunningApplication.runningApplications(withBundleIdentifier: id).first(where: {
                    $0.processIdentifier != getpid()
                })
            {
                other.activate(options: [.activateAllWindows])
                return
            }
            app.setActivationPolicy(.accessory)
            let delegate = TypeXDelegate()
            app.delegate = delegate
            app.run()
            withExtendedLifetime(delegate) {}
        }
    }

#endif

import AppKit
import Foundation

@main struct Fixture {
    @MainActor static func main() {
        let args = CommandLine.arguments
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let window = NSWindow(
            contentRect: NSRect(x: 90, y: 150, width: 530, height: 280),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "TypeX · AX test fixture"
        let text = NSTextView(frame: NSMakeRect(0, 0, 492, 10000))
        let body =
            "OFFSCREEN_98173 TypeX\n" + String(repeating: "语音输入 test — Appshots\n", count: 610)
            + "Before 一🪐二 NovaZephyr-71 之后 TAIL_27291"
        text.string = body
        text.isRichText = false
        text.isEditable = true
        text.isVerticallyResizable = true
        let scroll = NSScrollView(frame: NSMakeRect(8, 50, 510, 220))
        scroll.hasVerticalScroller = true
        scroll.documentView = text
        window.contentView!.addSubview(scroll)
        let pw = NSSecureTextField(frame: NSMakeRect(8, 13, 200, 24))
        pw.stringValue = "NEVER_READ_36820"
        window.contentView!.addSubview(pw)
        let label = NSTextField(labelWithString: "VISIBLE_74152")
        label.frame = NSMakeRect(224, 10, 230, 25)
        window.contentView!.addSubview(label)
        let other = NSWindow(
            contentRect: NSRect(x: 100, y: 150, width: 260, height: 100), styleMask: [.titled], backing: .buffered,
            defer: false)
        other.title = "Never mix windows"
        other.contentView!.addSubview(NSTextField(labelWithString: "UNRELATED_98331"))
        other.orderFront(nil)
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        let range = (body as NSString).range(of: "NovaZephyr-71")
        if args.contains("secure") {
            window.makeFirstResponder(pw)
        } else {
            window.makeFirstResponder(text)
            text.setSelectedRange(range)
            text.scrollRangeToVisible(range)
        }
        print("\(getpid()) \(window.windowNumber) \(other.windowNumber)")
        fflush(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { app.terminate(nil) }
        app.run()
        withExtendedLifetime([window, other]) {}
    }
}

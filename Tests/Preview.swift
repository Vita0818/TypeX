import AppKit
import SwiftUI

@MainActor
enum Preview {
    static func render(to directory: URL) async throws {
        _ = NSApplication.shared
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for (page, name) in [
            (Page.speak, "TypeX"), (.speak, "Setup"), (.library, "History"), (.models, "Models"),
            (.options, "Preferences"), (.speak, "Dark"),
        ] {
            let model = Session(preview: true)
            model.page = page
            if name == "Setup" {
                model.axAllowed = false
                model.micAllowed = false
                model.hotkeyIssue = "原版听写正在使用 ⌘.，退出原版后将自动启用。"
            }
            if name == "History" {
                model.entries = [
                    Entry(
                        app: "示例文档", raw: "请把诺瓦泽夫71加入项目。", text: "请把 NovaZephyr-71 加入项目。", duration: 3.17,
                        source: "AX")
                ]
            }
            let win = TypeXDelegate.window(model: model, quit: {}, retry: {})
            win.appearance = NSAppearance(named: name == "Dark" ? .darkAqua : .aqua)
            let host = win.contentView!
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(140))
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
            host.cacheDisplay(in: host.bounds, to: rep)
            let png = rep.representation(using: .png, properties: [:])!
            try png.write(to: directory.appendingPathComponent(name + ".png"))
            print("Rendered", name, rep.pixelsWide, rep.pixelsHigh)
            win.close()
        }
    }
}
#if JUST_PREVIEW
    @main enum Previews {
        @MainActor static func main() async throws {
            try await Preview.render(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        }
    }
#endif

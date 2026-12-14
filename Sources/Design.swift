import AppKit
import SwiftUI

enum Ink {
    static let orange = Color(red: 0.94, green: 0.345, blue: 0.185)
    static let slate = Color(nsColor: .secondaryLabelColor)
    static var paper: Color { dynamic(0xffffff, 0x202124) }
    static var surface: Color { dynamic(0xfafaf9, 0x18191b) }
    static var rail: Color { dynamic(0xf1f1ef, 0x222326) }
    static var active: Color { dynamic(0xffffff, 0x393a3e) }
    static var line: Color { dynamic(0xe7e7e5, 0x36373b) }
    static var strong: Color { dynamic(0x1c1d21, 0xf1f1f2) }
    static var soft: Color { dynamic(0xffeee6, 0x45291f) }
    static var accentText: Color { dynamic(0xbc4219, 0xff9770) }
    static func dynamic(_ light: Int, _ dark: Int) -> Color {
        Color(
            nsColor: NSColor(name: nil) { appearance in
                let n = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
                return NSColor(
                    srgbRed: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: 1)
            })
    }
}

struct Mark: View {
    // Use the exact same master as the Finder icon. Compensate for the
    // transparent Dock margins inside the existing 35-point sidebar slot.
    private static let asset: NSImage = {
        #if TYPEX_TEST
            let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                .appendingPathComponent("Assets/TypeX-1024.png")
            let image = NSImage(contentsOf: file)
        #else
            let image = Bundle.main.url(forResource: "TypeXMark", withExtension: "png").flatMap {
                NSImage(contentsOf: $0)
            }
        #endif
        return image ?? NSApp.applicationIconImage
    }()
    var body: some View {
        Image(nsImage: Self.asset)
            .resizable().interpolation(.high)
            .aspectRatio(1, contentMode: .fit)
            .scaleEffect(1.19)
            .accessibilityHidden(true)
    }
}

struct SectionBox<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Ink.paper, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(Ink.line, lineWidth: 1))
    }
}

struct MiniIcon: View {
    let name: String
    var major = false
    var body: some View {
        Image(systemName: name).font(.system(size: 14, weight: .medium)).foregroundStyle(
            major ? Ink.accentText : Ink.strong
        )
        .frame(width: 32, height: 32).background(
            major ? Ink.soft : Ink.rail, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}
struct SettingRow<Trailing: View>: View {
    var icon: String
    var title: String
    var hint: String?
    var major: Bool
    var action: Trailing
    init(
        _ icon: String, _ title: String, _ hint: String? = nil, major: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.hint = hint
        self.major = major
        action = trailing()
    }
    var body: some View {
        HStack(spacing: 13) {
            MiniIcon(name: icon, major: major)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .medium))
                if let hint {
                    Text(hint).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(3).fixedSize(
                        horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 10)
            action
        }.padding(.horizontal, 17).padding(.vertical, 13).frame(minHeight: 59)
    }
}
struct Rule: View {
    var body: some View { Rectangle().fill(Ink.line).frame(height: 1).padding(.leading, 62) }
}
struct Caption: View {
    let title: String
    init(_ s: String) { title = s }
    var body: some View {
        Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).padding(.leading, 3)
    }
}
struct Keys: View {
    let shortcut: Shortcut
    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(shortcut.display.enumerated()), id: \.offset) { _, char in
                Text(String(char)).font(.system(size: 15, weight: .medium, design: .rounded))
                    .frame(minWidth: 23, minHeight: 23)
                    .background(Ink.active, in: RoundedRectangle(cornerRadius: 5))
                    .overlay(RoundedRectangle(cornerRadius: 5).stroke(Ink.line, lineWidth: 1))
                    .shadow(color: .black.opacity(0.11), radius: 0, y: 1)
            }
        }.accessibilityLabel(shortcut.display)
    }
}
struct CopyText: View {
    let text: String
    @State private var done = false
    var body: some View {
        Button {
            Paste.copy(text)
            done = true
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                done = false
            }
        } label: {
            Label(done ? "已复制" : "复制", systemImage: done ? "checkmark" : "doc.on.doc")
                .font(.system(size: 12, weight: .medium)).frame(minWidth: 56)
        }.buttonStyle(.bordered).controlSize(.small)
    }
}

struct LineWave: View {
    var levels: [CGFloat]
    var active: Bool
    var body: some View {
        Canvas { ctx, size in
            let half = size.width / 2
            let n = max(2, Int((half - 66) / 5.7))
            let gap = (half - 66) / CGFloat(n)
            for sign in [-1.0, 1.0] {
                for i in 0..<n {
                    let t = Double(i) / Double(n - 1)
                    let envelope = 0.10 + 0.9 * exp(-pow((t - 0.34) / 0.32, 2))
                    let detail = 0.19 + 0.81 * abs(sin(t * 21.6 + sign * 0.29) * 0.69 + cos(t * 44.3) * 0.31)
                    let level = Double(levels[min(levels.count - 1, Int(t * Double(levels.count - 1)))])
                    let height = 3.1 + (active ? (level * 68 + 7) * envelope : 55 * detail * envelope)
                    let p = half + CGFloat(sign) * (56 + CGFloat(i) * gap)
                    let bar = CGRect(x: p - 1.45, y: size.height / 2 - height / 2, width: 2.9, height: height)
                    let opacity = (active ? 0.98 : 0.73) * (1 - t * 0.87)
                    ctx.fill(Path(roundedRect: bar, cornerRadius: 1.45), with: .color(Ink.orange.opacity(opacity)))
                }
            }
        }.accessibilityHidden(true)
    }
}

struct Home: View {
    @ObservedObject var model: Session
    @State private var hover = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionBox {
                VStack(spacing: 14) {
                    ZStack {
                        LineWave(levels: model.bars, active: model.stage == .recording).padding(.horizontal, 16)
                        Circle().fill(Ink.orange.opacity(0.065)).frame(width: 104, height: 104)
                        Circle().fill(Ink.orange.opacity(0.13)).frame(width: 88, height: 88)
                        Button {
                            model.toggle(trial: true)
                        } label: {
                            ZStack {
                                Circle().fill(
                                    LinearGradient(
                                        colors: [Color(red: 1, green: 0.47, blue: 0.23), Ink.orange],
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
                                if [.speech, .polishing, .inserting, .opening].contains(model.stage) {
                                    ProgressView().controlSize(.small).colorScheme(.dark)
                                } else {
                                    Image(systemName: model.stage == .recording ? "stop.fill" : "mic.fill")
                                        .font(.system(size: 29, weight: .medium)).foregroundStyle(.white)
                                }
                            }.frame(width: 71, height: 71)
                        }
                        .buttonStyle(.plain).shadow(color: Ink.orange.opacity(0.22), radius: 6, y: 3)
                        .scaleEffect(hover ? 1.04 : 1).animation(.easeOut(duration: 0.16), value: hover)
                        .onHover { hover = $0 }
                        .help(model.busy ? "结束录音" : "在 TypeX 内试录，不读取其他窗口")
                        .accessibilityLabel(model.busy ? "停止" : "试录")
                    }.frame(height: 110)
                    if !model.busy && model.hotkeyIssue != nil {
                        Text("点击麦克风试录").font(.system(size: 16, weight: .semibold))
                        Text("试录只处理这段语音，不读取其他窗口").font(.system(size: 12)).foregroundStyle(.secondary)
                    } else if !model.busy {
                        HStack(spacing: 9) {
                            Text("按下")
                            Keys(shortcut: model.prefs.shortcut)
                            Text("开始听写")
                        }.font(.system(size: 16, weight: .semibold))
                        Text("再次按下结束，或点击麦克风试录").font(.system(size: 12)).foregroundStyle(.secondary)
                    } else {
                        HStack {
                            Text(model.stage.title)
                            Text(durationText(model.elapsed)).monospacedDigit()
                        }
                        .font(.system(size: 17, weight: .semibold))
                        Button("取消本次听写  esc") { model.cancel() }
                            .buttonStyle(.plain).font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                }.frame(maxWidth: .infinity).padding(.top, 19).padding(.bottom, 23)
            }
            if let issue = model.hotkeyIssue {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle")
                    Text(issue).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 3)
                    Button("更改快捷键") { model.page = .options }.buttonStyle(.plain).fontWeight(.medium)
                }.font(.system(size: 12)).foregroundStyle(Ink.accentText).padding(12)
                    .background(Ink.soft, in: RoundedRectangle(cornerRadius: 10))
            }
            if !model.hasKey || !model.micAllowed || !model.axAllowed {
                SectionBox {
                    if !model.hasKey {
                        SettingRow("key", "配置 OpenRouter", "使用自己的密钥进行转写和润色", major: true) {
                            Button("设置密钥") { model.page = .models }
                        }
                        if !model.micAllowed || !model.axAllowed { Rule() }
                    }
                    if !model.micAllowed {
                        SettingRow("mic", "麦克风", "仅在听写时采集声音") {
                            Button("允许访问") { model.openPrivacy("Microphone") }
                        }
                        if !model.axAllowed { Rule() }
                    }
                    if !model.axAllowed {
                        SettingRow("cursorarrow.click", "辅助功能", "用于读取焦点窗口和自动上屏") {
                            Button("前往设置") { model.openPrivacy("Accessibility") }
                        }
                    }
                }
            }
            SectionBox {
                SettingRow("macwindow", "屏幕上下文", "锁定当前窗口，包含光标前后和可访问的屏外文字") {
                    Toggle("", isOn: $model.prefs.useWindow).labelsHidden().toggleStyle(.switch)
                        .disabled(!model.prefs.polish || model.busy).accessibilityLabel("屏幕上下文")
                }
                Rule()
                SettingRow("wand.and.stars", "自动润色", model.prefs.polish ? model.prefs.writingModel : "关闭后直接使用转写原文")
                {
                    Toggle("", isOn: $model.prefs.polish).labelsHidden().toggleStyle(.switch)
                        .disabled(model.busy).accessibilityLabel("自动润色")
                }
            }
            if let entry = model.last ?? model.entries.first {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Caption("最近一次")
                        Spacer()
                        Button("全部历史  ›") { model.page = .library }.buttonStyle(.plain).foregroundStyle(.secondary)
                            .font(.system(size: 12))
                    }
                    SectionBox {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(entry.text).textSelection(.enabled).font(.system(size: 14)).lineSpacing(2.5)
                                if let note = model.resultNote {
                                    Text(note).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            CopyText(text: entry.text)
                        }.padding(16)
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "lock.shield").foregroundStyle(.secondary)
                    Text(
                        model.prefs.useWindow && model.prefs.polish
                            ? "音频和窗口文字将发给所选模型。历史不含窗口快照。" : "音频将发给所选语音模型。当前不发送窗口内容。"
                    )
                    .fixedSize(horizontal: false, vertical: true)
                }.font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 3)
            }
        }
    }
}

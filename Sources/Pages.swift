import AppKit
import SwiftUI

struct LogRow: View {
    let entry: Entry
    let onDelete: () -> Void
    @State private var showRaw = false
    @State private var confirm = false
    var body: some View {
        SectionBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(entry.app).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Text(
                        entry.created,
                        format: .dateTime.month().day().hour().minute().locale(Locale(identifier: "zh_Hans_CN"))
                    ).font(.caption).foregroundStyle(.secondary)
                    Text(durationText(entry.duration)).monospacedDigit().font(.caption).foregroundStyle(.secondary)
                    if !entry.source.isEmpty {
                        Text(entry.source).font(.system(size: 10, weight: .medium)).padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Ink.rail, in: RoundedRectangle(cornerRadius: 4))
                    }
                    Spacer()
                    Button {
                        confirm = true
                    } label: {
                        Image(systemName: "trash").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain).help("删除本条").accessibilityLabel("删除")
                    .alert("删除这条听写记录？", isPresented: $confirm) {
                        Button("取消", role: .cancel) {}
                        Button("删除", role: .destructive) { onDelete() }
                    } message: {
                        Text("删除后无法恢复。")
                    }
                }
                Text(showRaw ? entry.raw : entry.text).textSelection(.enabled).font(.system(size: 14))
                    .lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading)
                HStack {
                    if entry.raw != entry.text {
                        Button(showRaw ? "查看润色结果" : "查看转写原文") { showRaw.toggle() }
                            .buttonStyle(.plain).foregroundStyle(Ink.accentText).font(.system(size: 12))
                    }
                    Spacer()
                    CopyText(text: showRaw ? entry.raw : entry.text)
                }
            }.padding(16)
        }
    }
}
struct LibraryPage: View {
    @ObservedObject var model: Session
    @State private var query = ""
    var matches: [Entry] {
        guard !query.isEmpty else { return model.entries }
        return model.entries.filter {
            $0.text.localizedCaseInsensitiveContains(query) || $0.raw.localizedCaseInsensitiveContains(query)
                || $0.app.localizedCaseInsensitiveContains(query)
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索原文、润色结果或应用", text: $query).textFieldStyle(.plain)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                    }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }.padding(12).background(Ink.paper, in: RoundedRectangle(cornerRadius: 11))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(Ink.line))
            let results = matches
            if results.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: query.isEmpty ? "waveform.badge.plus" : "text.magnifyingglass")
                        .font(.system(size: 32, weight: .light)).foregroundStyle(Ink.accentText)
                        .frame(width: 68, height: 68).background(Ink.soft, in: Circle())
                    Text(query.isEmpty ? "还没有听写记录" : "没有找到相关记录").font(.system(size: 17, weight: .semibold))
                    Text(query.isEmpty ? "完成第一次听写后，可在这里查看原文和润色结果。" : "换一个词，或试试应用名称。")
                        .font(.system(size: 13)).foregroundStyle(.secondary)
                    if query.isEmpty { Button("前往听写") { model.page = .speak }.padding(.top, 4) }
                }.frame(maxWidth: .infinity, minHeight: 306)
            } else {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(results) { item in
                        LogRow(entry: item) { model.delete(item) }
                    }
                }
            }
        }
    }
}

struct ModelPage: View {
    @ObservedObject var model: Session
    @State private var draft = ""
    @State private var editKey = false
    @State private var reset = false
    @State private var changed = false

    @ViewBuilder private func modelField(
        _ icon: String, _ name: String, _ field: Binding<String>, _ initial: String
    ) -> some View {
        HStack(spacing: 13) {
            MiniIcon(name: icon)
            VStack(alignment: .leading, spacing: 6) {
                Text(name).font(.system(size: 13, weight: .medium))
                TextField(initial, text: field)
                    .font(.system(size: 13, design: .monospaced)).textFieldStyle(.plain)
                    .foregroundStyle(Preferences.validModel(field.wrappedValue) ? Ink.slate : Ink.accentText)
                    .accessibilityLabel(name)
            }
            if initial != field.wrappedValue {
                Button("恢复") { field.wrappedValue = initial }.controlSize(.small)
            }
        }.padding(.horizontal, 17).padding(.vertical, 15)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            SectionBox {
                SettingRow(
                    "key", "OpenRouter", model.hasKey ? "密钥已保存到 TypeX 专用钥匙串" : "请填写自己的 OpenRouter API 密钥",
                    major: true
                ) {
                    if model.hasKey {
                        Button(editKey ? "取消更换" : "更换密钥") {
                            editKey.toggle()
                            draft = ""
                            changed = false
                        }
                    }
                }
                if !model.hasKey || editKey {
                    HStack {
                        SecureField("sk-or-…", text: $draft)
                            .textFieldStyle(.roundedBorder).onSubmit { save() }
                        Button("保存") { save() }.disabled(draft.isEmpty)
                    }.padding(.horizontal, 16).padding(.bottom, 14)
                }
                if changed {
                    Text("密钥已更新").font(.caption).foregroundStyle(.secondary).padding(.leading, 62).padding(
                        .bottom, 10)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Caption("模型 ID")
                SectionBox {
                    modelField("waveform", "语音转写", $model.prefs.speechModel, Preferences().speechModel)
                    Rule()
                    modelField("wand.and.stars", "文本润色", $model.prefs.writingModel, Preferences().writingModel)
                }
                Text("支持手动输入 OpenRouter 模型 ID。语音模型需支持语音转写接口和 WAV 输入。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Caption("润色提示词")
                    Spacer()
                    Button("恢复默认") { reset = true }.buttonStyle(.plain).font(.caption).foregroundStyle(
                        Ink.accentText
                    )
                    .disabled(model.prefs.instructions == Preferences.baseInstruction)
                    .alert("恢复默认提示词？", isPresented: $reset) {
                        Button("取消", role: .cancel) {}
                        Button("恢复默认", role: .destructive) {
                            model.prefs.instructions = Preferences.baseInstruction
                        }
                    }
                }
                TextEditor(text: $model.prefs.instructions)
                    .scrollContentBackground(.hidden).font(.system(size: 14)).lineSpacing(4)
                    .padding(10).frame(height: 151)
                    .background(Ink.paper, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Ink.line))
                    .accessibilityLabel("润色提示词")
                Text("自动保存。留空时使用默认提示词。窗口文字仅用于校对。").font(.caption).foregroundStyle(.secondary)
            }
        }.disabled(model.busy).onDisappear {
            draft = ""
            editKey = false
        }
    }
    private func save() {
        guard !draft.isEmpty else { return }
        if model.setKey(draft) {
            draft = ""
            editKey = false
            changed = true
        }
    }
}

struct PreferencesPage: View {
    @ObservedObject var model: Session
    var retry: () -> Void
    @State private var pendingDays: Int?
    private func access(_ name: String, allowed: Bool, area: String, icon: String, hint: String) -> some View {
        SettingRow(icon, name, hint) {
            if allowed {
                Label("已允许", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.secondary)
            } else {
                Button("前往设置") { model.openPrivacy(area) }
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 17) {
            SectionBox {
                SettingRow("command", "听写快捷键", "按一次开始，再按一次结束") {
                    Menu {
                        ForEach(Shortcut.choices, id: \.display) { item in
                            Button(item.display) {
                                model.prefs.shortcut = item
                                retry()
                            }
                        }
                    } label: {
                        Text(model.prefs.shortcut.display).frame(width: 80)
                    }.fixedSize()
                }
                if let problem = model.hotkeyIssue {
                    Text(problem).font(.caption).foregroundStyle(Ink.accentText).padding(.leading, 62).padding(
                        .bottom, 10)
                }
                Rule()
                SettingRow("globe", "口述语言") {
                    Picker("", selection: $model.prefs.language) {
                        Text("自动 · 中英混说").tag("auto")
                        Text("中文").tag("zh")
                        Text("English").tag("en")
                    }.labelsHidden().frame(width: 150)
                }
                Rule()
                SettingRow("rectangle.topthird.inset.filled", "刘海计时", "无刘海时显示在屏幕上沿") {
                    if model.prefs.notch {
                        Picker(
                            "动效节奏",
                            selection: Binding(
                                get: { model.prefs.notchPace ?? .balanced },
                                set: { tempo in
                                    model.prefs.notchPace = tempo
                                    model.onNotchPreview?()
                                })
                        ) {
                            ForEach(NotchPace.allCases, id: \.self) { pace in
                                Text("节奏 · \(pace.name)").tag(pace)
                            }
                        }.labelsHidden().frame(width: 117).help("动效节奏，只影响刘海显示")
                        Button {
                            model.onNotchPreview?()
                        } label: {
                            Image(systemName: "play.circle").font(.system(size: 17))
                        }.buttonStyle(.plain).help("预览刘海动效，不录音").accessibilityLabel("预览刘海动效")
                    }
                    Toggle("", isOn: $model.prefs.notch).labelsHidden().toggleStyle(.switch)
                }
                Rule()
                SettingRow("text.cursor", "自动上屏", "焦点改变时只保存结果") {
                    Toggle("", isOn: $model.prefs.paste).labelsHidden().toggleStyle(.switch)
                }
                Rule()
                SettingRow("doc.on.clipboard", "粘贴后恢复剪贴板") {
                    Toggle("", isOn: $model.prefs.restoreClipboard).labelsHidden().toggleStyle(.switch).disabled(
                        !model.prefs.paste)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Caption("隐私与权限")
                SectionBox {
                    access("麦克风", allowed: model.micAllowed, area: "Microphone", icon: "mic", hint: "仅在听写时使用")
                    Rule()
                    access(
                        "辅助功能", allowed: model.axAllowed, area: "Accessibility", icon: "cursorarrow.click",
                        hint: "读取窗口文字和自动输入")
                    Rule()
                    SettingRow("text.viewfinder", "本机 OCR 兜底", "窗口没有可读文字时在本机识别，图片不上传、不保存") {
                        Toggle("", isOn: $model.prefs.allowOCR).labelsHidden().toggleStyle(.switch)
                    }
                    if model.prefs.allowOCR {
                        Rule()
                        access(
                            "屏幕录制", allowed: model.screenAllowed, area: "ScreenCapture", icon: "display",
                            hint: "可选，仅 OCR 需要")
                    }
                    Rule()
                    SettingRow("clock", "历史保留时长") {
                        Menu {
                            ForEach([7, 30, 90, 0], id: \.self) { n in
                                Button(n == 0 ? "永久" : "\(n) 天") {
                                    if n > 0
                                        && model.entries.contains(where: {
                                            -$0.created.timeIntervalSinceNow > Double(n) * 86400
                                        })
                                    {
                                        pendingDays = n
                                    } else {
                                        model.retention(n)
                                    }
                                }
                            }
                        } label: {
                            Text(model.prefs.historyDays == 0 ? "永久" : "\(model.prefs.historyDays) 天").frame(
                                width: 78)
                        }.fixedSize()
                    }
                }
                Text("启用屏幕上下文后，当前窗口的可读文字将与转写原文一起发给润色模型。窗口快照不写入历史。")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Caption("系统")
                SectionBox {
                    SettingRow("menubar.rectangle", "显示菜单栏图标", "隐藏后重新打开 TypeX 即可进入主窗口") {
                        Toggle("", isOn: $model.prefs.menuBar).labelsHidden().toggleStyle(.switch)
                    }
                    Rule()
                    SettingRow("sunrise", "登录时启动") {
                        Toggle("", isOn: Binding(get: { model.login }, set: model.setLogin)).labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }
        }.disabled(model.busy)
            .alert(
                "缩短保留时间？",
                isPresented: Binding(get: { pendingDays != nil }, set: { if !$0 { pendingDays = nil } }),
                presenting: pendingDays
            ) { days in
                Button("取消", role: .cancel) {}
                Button("删除过期记录", role: .destructive) { model.retention(days) }
            } message: { days in
                Text("将永久删除 \(days) 天前的 TypeX 历史。")
            }
    }
}

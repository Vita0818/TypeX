import AppKit
import SwiftUI

struct MainScreen: View {
    @ObservedObject var model: Session
    var quit: () -> Void
    var retry: () -> Void

    var headline: String {
        switch model.page {
        case .speak: return "听写"
        case .library: return "历史记录"
        case .models: return "模型与润色"
        case .options: return "偏好设置"
        }
    }
    var status: (String, Color) {
        if model.busy { return (model.stage.title, Ink.orange) }
        if !model.hasKey { return ("待配置", Ink.orange) }
        if !model.micAllowed || !model.axAllowed { return ("待授权", Ink.orange) }
        if model.hotkeyIssue != nil { return ("快捷键暂停", Ink.orange) }
        return ("已就绪", Color(red: 0.12, green: 0.62, blue: 0.42))
    }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Mark().frame(width: 35, height: 35)
                    Text("TypeX").font(.system(size: 23, weight: .bold, design: .rounded)).tracking(-0.6)
                }.padding(.leading, 11).padding(.bottom, 33)
                ForEach(Page.allCases, id: \.self) { (page: Page) in
                    let isSelected = page == model.page
                    Button {
                        model.page = page
                        model.reloadPermissions()
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: page.icon).font(.system(size: 15, weight: .medium)).frame(width: 19)
                                .foregroundStyle(isSelected ? Ink.orange : Ink.slate)
                            Text(page.rawValue).font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                            Spacer()
                        }.padding(.horizontal, 12).frame(height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? Ink.active : .clear)
                                    .shadow(color: .black.opacity(isSelected ? 0.055 : 0), radius: 2, y: 1)
                            )
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.bottom, 5)
                }
                Spacer()
                Button {
                    model.page = .models
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "point.3.connected.trianglepath.dotted").font(.system(size: 15))
                            .frame(width: 26, height: 26).background(
                                Ink.paper, in: RoundedRectangle(cornerRadius: 7))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("OpenRouter").font(.system(size: 12, weight: .medium))
                            Text(model.hasKey ? "密钥已配置" : "尚未配置").font(.system(size: 10.5)).foregroundStyle(
                                .secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).padding(.horizontal, 9)
                Rectangle().fill(Ink.line).frame(height: 1).padding(.vertical, 16)
                HStack {
                    Text(
                        "TypeX  \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.3")"
                    ).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(
                        .secondary)
                    Spacer()
                    Button(action: quit) {
                        Image(systemName: "power").foregroundStyle(.secondary).font(.system(size: 13))
                    }
                    .buttonStyle(.plain).accessibilityLabel("退出 TypeX").help("退出 TypeX")
                }.padding(.horizontal, 11)
            }.padding(.top, 51).padding(.horizontal, 13).padding(.bottom, 23)
                .frame(width: 185).background(Ink.rail)
            Rectangle().fill(Ink.line).frame(width: 1)
            VStack(spacing: 0) {
                HStack(alignment: .center) {
                    Text(headline).font(.system(size: 24, weight: .bold))
                    Spacer()
                    if model.page == .speak {
                        HStack(spacing: 6) {
                            Circle().fill(status.1).frame(width: 7, height: 7)
                            Text(status.0).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        }
                    } else if model.page == .library {
                        Text("\(model.entries.count) 条").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }.padding(.top, 48).padding(.horizontal, 32).padding(.bottom, 20)
                if let message = model.message {
                    HStack(alignment: .center, spacing: 10) {
                        Image(systemName: "info.circle")
                        Text(message).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button {
                            model.message = nil
                        } label: {
                            Image(systemName: "xmark")
                        }.buttonStyle(.plain)
                    }.font(.system(size: 12)).padding(10).foregroundStyle(Ink.accentText)
                        .background(Ink.soft, in: RoundedRectangle(cornerRadius: 10)).padding(.horizontal, 32)
                        .padding(.bottom, 12)
                }
                ScrollView {
                    Group {
                        switch model.page {
                        case .speak: Home(model: model)
                        case .library: LibraryPage(model: model)
                        case .models: ModelPage(model: model)
                        case .options: PreferencesPage(model: model, retry: retry)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 32).padding(.top, 2).padding(.bottom, 28)
                }.id(model.page)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).background(Ink.surface)
        }.tint(Ink.orange).foregroundStyle(Ink.strong).ignoresSafeArea()
    }
}

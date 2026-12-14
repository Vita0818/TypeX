@preconcurrency import AVFoundation
import AppKit
import Combine
import ServiceManagement
import SwiftUI

enum Page: String, CaseIterable {
    case speak = "听写"
    case library = "历史记录"
    case models = "模型与润色"
    case options = "偏好设置"
    var icon: String {
        switch self {
        case .speak: "waveform"
        case .library: "clock.arrow.circlepath"
        case .models: "slider.horizontal.3"
        case .options: "gearshape"
        }
    }
}
enum Stage: Equatable {
    case idle, opening, recording, speech, polishing, inserting
    var title: String {
        switch self {
        case .idle: "就绪"
        case .opening: "正在启动"
        case .recording: "录音中"
        case .speech: "正在转写"
        case .polishing: "正在润色"
        case .inserting: "正在输入"
        }
    }
}
func durationText(_ seconds: Double) -> String {
    let time = max(0, Int(seconds))
    return String(format: "%02d:%02d", time / 60, time % 60)
}

@MainActor
final class Session: ObservableObject {
    let preview: Bool
    let home: URL
    private let mic = Microphone()
    private var history: History?
    private var router: Router
    private var sessionID: UUID?
    private var sink: AudioSink?
    private var origin: Origin?
    private var task: Task<Void, Never>?
    private var windowData: Task<Context, Never>?
    private var lockedPreferences = Preferences()
    private var clock: Timer?
    private var startTime: ContinuousClock.Instant?
    private var safeToSave = true
    private var pendingStop = false

    @Published var prefs: Preferences {
        didSet {
            guard oldValue != prefs, !preview, safeToSave else { return }
            do { try prefs.store(at: home) } catch { message = "设置未写入，请检查磁盘权限。" }
            if oldValue.notch && !prefs.notch { onStatus?(stage, nil) }
            if oldValue.shortcut != prefs.shortcut || oldValue.menuBar != prefs.menuBar { onBindingChange?() }
        }
    }
    @Published var page = Page.speak
    @Published var stage: Stage = .idle
    @Published var hasKey = false
    @Published var micAllowed = false
    @Published var axAllowed = false
    @Published var screenAllowed = false
    @Published var login = false
    @Published var hotkeyIssue: String?
    @Published var message: String?
    @Published var entries: [Entry] = []
    @Published var elapsed: Double = 0
    @Published var bars = [CGFloat](repeating: 0, count: 32)
    @Published var last: Entry?
    @Published var resultNote: String?
    var onStatus: ((Stage, String?) -> Void)?
    var onOpen: ((Page) -> Void)?
    var onBindingChange: (() -> Void)?
    var onNotchPreview: (() -> Void)?
    var busy: Bool { stage != .idle }

    init(preview: Bool = false, home: URL = Preferences.home, router: Router = Router()) {
        self.preview = preview
        self.home = home
        self.router = router
        self.prefs = Preferences()
        if preview {
            hasKey = true
            micAllowed = true
            axAllowed = true
            screenAllowed = false
            return
        }
        do {
            prefs = try Preferences.load(at: home)
        } catch {
            safeToSave = false
            message = "设置文件无法读取，已保护原文件。可以重新打开或检查文件权限。"
        }
        do {
            let store = try History(at: home)
            history = store
            try store.expire(days: prefs.historyDays)
            entries = try store.list()
        } catch { message = error.localizedDescription }
        hasKey = Vault.exists()
        reloadPermissions()
    }
    func reloadPermissions() {
        guard !preview else { return }
        let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let ax = AXIsProcessTrusted()
        let screen = CGPreflightScreenCaptureAccess()
        let enabled = SMAppService.mainApp.status == .enabled
        if micAllowed != mic { micAllowed = mic }
        if axAllowed != ax { axAllowed = ax }
        if screenAllowed != screen { screenAllowed = screen }
        if login != enabled { login = enabled }
    }
    func openPrivacy(_ area: String) {
        guard !preview else { return }
        if area == "Microphone", AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            Task {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                reloadPermissions()
            }
            return
        }
        if area == "Accessibility" && !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        if area == "ScreenCapture" && !screenAllowed { _ = CGRequestScreenCaptureAccess() }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + area) {
            NSWorkspace.shared.open(url)
        }
    }
    func setLogin(_ enabled: Bool) {
        guard !preview else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            }
        } catch { message = "无法更改登录启动设置。请将 TypeX 放到「应用程序」后重试。" }
        reloadPermissions()
    }
    func setKey(_ key: String) -> Bool {
        guard !preview else { return false }
        do {
            try Vault.save(key, replace: true)
            hasKey = true
            message = nil
            return true
        } catch {
            message = error.localizedDescription
            return false
        }
    }
    func delete(_ e: Entry) {
        do {
            try history?.remove(e.id)
            entries.removeAll { $0.id == e.id }
            if last?.id == e.id {
                last = nil
                resultNote = nil
            }
        } catch { message = error.localizedDescription }
    }
    func retention(_ days: Int) {
        do {
            try history?.expire(days: days)
            if let history { entries = try history.list() }
            if let last, !entries.contains(where: { $0.id == last.id }) {
                self.last = nil
                resultNote = nil
            }
            prefs.historyDays = days
        } catch { message = error.localizedDescription }
    }
    func toggle(trial: Bool = false) {
        if stage == .opening {
            pendingStop = true
            return
        }
        if stage == .recording {
            stop()
            return
        }
        guard !busy, !preview else { return }
        message = nil
        reloadPermissions()
        guard hasKey else {
            message = "请先配置 OpenRouter 密钥。"
            onOpen?(.models)
            return
        }
        guard Preferences.validModel(prefs.speechModel),
            !prefs.polish || Preferences.validModel(prefs.writingModel)
        else {
            message = "请检查模型 ID。"
            onOpen?(.models)
            return
        }
        let pinned: Origin?
        do { pinned = trial ? nil : try Origin.current() } catch {
            message = error.localizedDescription
            onStatus?(.idle, message)
            return
        }
        let id = UUID()
        sessionID = id
        origin = pinned
        lockedPreferences = prefs
        pendingStop = false
        elapsed = 0
        bars = .init(repeating: 0, count: 32)
        resultNote = nil
        change(.opening)
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let permitted = micAllowed ? true : await askForMic()
                guard sessionID == id, !Task.isCancelled else { return }
                guard permitted else {
                    fail("请在系统设置中允许麦克风访问。", id: id)
                    onOpen?(.options)
                    return
                }
                try Task.checkCancellation()
                guard sessionID == id else { return }
                if let pinned, !pinned.sameWindow { throw TypeXError.problem("目标窗口已切换，请在输入位置重新开始。") }
                if let target = pinned?.target, lockedPreferences.useWindow, lockedPreferences.polish {
                    let ocr = lockedPreferences.allowOCR
                    windowData = Task.detached(priority: .userInitiated) {
                        await WindowCapture.capture(target, allowOCR: ocr)
                    }
                }
                let input = try await mic.begin(id)
                guard sessionID == id, !Task.isCancelled else {
                    await mic.cancel(id)
                    return
                }
                sink = input
                startTime = .now
                change(.recording)
                let timer = Timer(timeInterval: 0.065, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.tick() }
                }
                RunLoop.main.add(timer, forMode: .common)
                clock = timer
                if pendingStop { stop() }
            } catch { fail(error.localizedDescription, id: id) }
        }
    }
    private func askForMic() async -> Bool {
        let ok = await AVCaptureDevice.requestAccess(for: .audio)
        micAllowed = ok
        return ok
    }
    private func tick() {
        guard stage == .recording, let startTime else { return }
        let d = startTime.duration(to: .now).components
        elapsed = Double(d.seconds) + Double(d.attoseconds) / 1e18
        var b = bars
        b.removeFirst()
        b.append(CGFloat(sink?.level() ?? 0))
        bars = b
    }
    private func stop() {
        guard stage == .recording, let id = sessionID else { return }
        tick()
        clock?.invalidate()
        clock = nil
        change(.speech)
        let config = lockedPreferences
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let recorded = try await mic.end(id)
                sink = nil
                try Task.checkCancellation()
                guard sessionID == id else { return }
                guard recorded.count > PCM.rate / 7 else { throw TypeXError.problem("录音太短，请再试一次。") }
                // Keychain prompts and IPC should not occupy the UI thread
                // during the transition from recording to transcription.
                let key = try await Task.detached(priority: .userInitiated) { try Vault.read() }.value
                try Task.checkCancellation()
                guard sessionID == id else { return }
                let raw = try await router.transcribe(samples: recorded, config: config, key: key)
                try Task.checkCancellation()
                guard sessionID == id else { return }
                if config.polish { change(.polishing) }
                let context = await windowData?.value ?? .none
                windowData = nil
                try Task.checkCancellation()
                let result = try await router.finish(raw: raw, context: context, config: config, key: key)
                try Task.checkCancellation()
                guard sessionID == id else { return }
                change(.inserting)
                let e = Entry(
                    app: origin?.target.name ?? "TypeX", raw: raw, text: result.text,
                    duration: Double(recorded.count) / Double(PCM.rate), source: result.context)
                last = e
                var archiveError = false
                do {
                    guard let history else { throw TypeXError.problem("历史库不可用。") }
                    try history.add(e)
                    try history.expire(days: config.historyDays)
                    entries = try history.list()
                } catch { archiveError = true }
                var delivered = false
                if let origin, config.paste {
                    delivered = await Paste.insert(e.text, origin: origin, preserve: config.restoreClipboard)
                }
                guard sessionID == id else { return }
                let fallback = origin == nil ? "已完成试录" : (config.paste ? "未自动上屏，请从历史复制" : "已保存")
                let note =
                    archiveError
                    ? "历史保存失败，结果可在首页复制" : (result.warning != nil ? "已保留原文" : (delivered ? "已发送到输入位置" : fallback))
                resultNote = note
                message = archiveError ? "历史未写入。请先复制本次结果。" : result.warning
                clean()
                change(.idle, note)
            } catch { fail(error.localizedDescription, id: id) }
        }
    }
    private func fail(_ text: String, id: UUID) {
        guard sessionID == id else { return }
        Task { await mic.cancel(id) }
        message = text
        clean()
        change(.idle, "听写未完成，打开 TypeX 查看")
    }
    func cancel() {
        guard let id = sessionID, stage != .inserting else { return }
        task?.cancel()
        Task { await mic.cancel(id) }
        clean()
        change(.idle, "已取消")
    }
    private func clean() {
        sessionID = nil
        origin = nil
        windowData?.cancel()
        windowData = nil
        task = nil
        clock?.invalidate()
        clock = nil
        sink = nil
        startTime = nil
        pendingStop = false
    }
    private func change(_ new: Stage, _ note: String? = nil) {
        stage = new
        onStatus?(new, note)
    }
}

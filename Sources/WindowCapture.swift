import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ScreenCaptureKit
import Vision

@MainActor
final class Origin {
    let app: NSRunningApplication
    let target: WindowTextSnapshot.Target
    private let input: AXUIElement?

    private init(app: NSRunningApplication, target: WindowTextSnapshot.Target, input: AXUIElement?) {
        self.app = app
        self.target = target
        self.input = input
    }

    private static func field(_ pid: pid_t) -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        let a = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(a, 0.06)
        return cuRawAttribute(a, name: "AXFocusedUIElement").flatMap(cuAXElement)
    }

    static func protectedField(_ f: AXUIElement?) -> Bool {
        if IsSecureEventInputEnabled() { return true }
        guard let f else { return false }
        AXUIElementSetMessagingTimeout(f, 0.06)
        let subrole: String? = cuAttribute(f, name: "AXSubrole")
        return subrole == "AXSecureTextField" || cuBoolAttribute(f, name: "AXProtectedContent") == true
    }

    static func frontID(_ pid: pid_t) -> CGWindowID? {
        if let ax = WindowTextSnapshot.focusedWindowID(pid: pid) { return ax }
        let entries =
            CGWindowListCopyWindowInfo([.excludeDesktopElements, .optionOnScreenOnly], kCGNullWindowID)
            as? [[String: Any]] ?? []
        for entry in entries {
            guard entry[kCGWindowOwnerPID as String] as? pid_t == pid,
                entry[kCGWindowLayer as String] as? Int == 0,
                let id = entry[kCGWindowNumber as String] as? UInt32,
                let b = entry[kCGWindowBounds as String] as? [String: NSNumber],
                (b["Width"]?.intValue ?? 0) > 90, (b["Height"]?.intValue ?? 0) > 80
            else { continue }
            return id
        }
        return nil
    }

    static func current() throws -> Origin? {
        guard let app = NSWorkspace.shared.frontmostApplication, app.processIdentifier != getpid() else {
            return nil
        }
        let pid = app.processIdentifier
        let f = field(pid)
        if protectedField(f) { throw TypeXError.problem("受保护的输入框，已跳过听写。") }
        guard let id = frontID(pid) else { return nil }
        return Origin(
            app: app,
            target: .init(pid: pid, window: id, name: app.localizedName ?? "应用", bundle: app.bundleIdentifier),
            input: f)
    }

    var sameWindow: Bool {
        !app.isTerminated && NSWorkspace.shared.frontmostApplication?.processIdentifier == target.pid
            && Self.frontID(target.pid) == target.window
    }
    func canPaste() -> Bool {
        guard AXIsProcessTrusted(), sameWindow else { return false }
        let current = Self.field(target.pid)
        guard !Self.protectedField(current) else { return false }
        if let input {
            let role: String? = cuAttribute(input, name: "AXRole")
            if ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"].contains(role ?? "") {
                guard let current, CFEqual(current, input) else { return false }
            }
        }
        return true
    }
}

enum WindowCapture {
    // Only switch on AX for the duration of a snapshot for browsers that need it.
    // Respect the screen reader's own accessibility state.
    private static func enableBrowserAX(_ t: WindowTextSnapshot.Target) -> (AXUIElement, String)? {
        guard AXIsProcessTrusted(), let app = NSRunningApplication(processIdentifier: t.pid) else { return nil }
        let electron =
            app.bundleURL.map {
                FileManager.default.fileExists(
                    atPath: $0.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path)
            } ?? false
        guard
            electron
                || [
                    "com.google.Chrome", "org.chromium.Chromium", "company.thebrowser.Browser",
                    "com.microsoft.edgemac", "com.brave.Browser",
                ].contains(t.bundle ?? "")
        else { return nil }
        let root = AXUIElementCreateApplication(t.pid)
        AXUIElementSetMessagingTimeout(root, 0.16)
        for name in ["AXManualAccessibility", "AXEnhancedUserInterface"] {
            guard let old = cuBoolAttribute(root, name: name) else { continue }
            if old { return nil }
            _ = AXUIElementSetAttributeValue(root, name as CFString, kCFBooleanTrue)
            if cuBoolAttribute(root, name: name) == true { return (root, name) }
        }
        return nil
    }

    private static func read(_ target: WindowTextSnapshot.Target) async -> WindowTextSnapshot.Result {
        guard !Task.isCancelled else { return .expired }
        let adjustment = enableBrowserAX(target)
        defer {
            if let (root, name) = adjustment,
                !(name == "AXEnhancedUserInterface" && NSWorkspace.shared.isVoiceOverEnabled)
            {
                _ = AXUIElementSetAttributeValue(root, name as CFString, kCFBooleanFalse)
            }
        }
        if adjustment != nil { try? await Task.sleep(for: .milliseconds(160)) }
        let first = WindowTextSnapshot.read(target)
        if adjustment != nil && first == .unreadable && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(480))
            return WindowTextSnapshot.read(target)
        }
        return first
    }

    static func capture(_ target: WindowTextSnapshot.Target, allowOCR: Bool) async -> Context {
        let result = await read(target)
        guard !Task.isCancelled else { return .none }
        switch result {
        case .restricted, .expired: return .none
        case .text(let text): return Context(body: text, source: "AX")
        case .unreadable:
            guard allowOCR, CGPreflightScreenCaptureAccess(), !IsSecureEventInputEnabled(),
                await Origin.frontID(target.pid) == target.window
            else { return .none }
            do {
                let available = try await SCShareableContent.excludingDesktopWindows(
                    true, onScreenWindowsOnly: true)
                guard !Task.isCancelled,
                    let w = available.windows.first(where: {
                        $0.windowID == target.window && $0.owningApplication?.processID == target.pid
                    })
                else { return .none }
                let filter = SCContentFilter(desktopIndependentWindow: w)
                let conf = SCStreamConfiguration()
                conf.width = max(1, Int(filter.contentRect.width * CGFloat(filter.pointPixelScale)))
                conf.height = max(1, Int(filter.contentRect.height * CGFloat(filter.pointPixelScale)))
                conf.showsCursor = false
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: conf)
                try Task.checkCancellation()
                let body = try recognize(image)
                if body.isEmpty || Task.isCancelled || IsSecureEventInputEnabled() { return .none }
                return Context(body: body, source: "OCR")
            } catch { return .none }
        }
    }

    static func recognize(_ image: CGImage) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

@MainActor
enum Paste {
    static func copy(_ text: String) {
        let b = NSPasteboard.general
        b.clearContents()
        b.setString(text, forType: .string)
    }
    // Restore only our own paste. A user copy made during the paste wins.
    static func put(_ text: String, into board: NSPasteboard, preserve: Bool, send: () -> Bool) async -> Bool {
        let count = board.changeCount
        var saved = [NSPasteboardItem]()
        if preserve {
            for original in board.pasteboardItems ?? [] {
                let item = NSPasteboardItem()
                for type in original.types {
                    guard let data = original.data(forType: type), item.setData(data, forType: type) else {
                        return false
                    }
                }
                saved.append(item)
            }
        }
        guard !Task.isCancelled, board.changeCount == count else { return false }
        board.clearContents()
        let written = board.setString(text, forType: .string)
        let stamp = board.changeCount
        let delivered = written && send()
        if preserve {
            if delivered { try? await Task.sleep(for: .milliseconds(420)) }
            if board.changeCount == stamp {
                board.clearContents()
                if !saved.isEmpty { board.writeObjects(saved) }
            }
        }
        return delivered
    }

    static func insert(_ text: String, origin: Origin, preserve: Bool) async -> Bool {
        guard origin.canPaste(), !Task.isCancelled else { return false }
        guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
            let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        return await put(text, into: .general, preserve: preserve) {
            guard origin.canPaste() else { return false }
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            return true
        }
    }
}

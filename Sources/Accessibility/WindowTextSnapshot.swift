// Adapted from EYHN/KWWKComputerUseCore's ComputerUseCore.flattenTree, AXHelpers
// and WindowResolution, MIT, commit 5201e300ceb58f2aaf501b20477aff5a912efb9a.
// The dictation variant visits only one window. Nodes never leave the reader.
#if !APPSTORE
    import AppKit
    import Carbon.HIToolbox
    import ApplicationServices
    import Foundation

    enum WindowTextSnapshot {
        struct Target: Equatable, Sendable {
            let pid: pid_t
            let window: CGWindowID
            let name: String
            let bundle: String?
        }

        enum Result: Sendable, Equatable {
            case text(String)
            case unreadable
            case restricted
            case expired
        }

        // Build the caret representation using UTF-16 offsets from AX. A broken
        // range must never cause a split inside a surrogate pair or drop text.
        static func focusText(value: String, selection: NSRange?, selected: String?) -> String {
            if let r = selection, r.location >= 0, r.length >= 0,
                r.location <= value.utf16.count, r.length <= value.utf16.count - r.location,
                let first = String.Index(
                    value.utf16.index(value.utf16.startIndex, offsetBy: r.location), within: value),
                let last = String.Index(
                    value.utf16.index(value.utf16.startIndex, offsetBy: r.location + r.length), within: value),
                selected?.isEmpty != false || selected == String(value[first..<last])
            {
                let prefix = value[..<first]
                let suffix = value[last...]
                let mark = first == last ? "⟦caret⟧" : "⟦selection⟧\(value[first..<last])⟦/selection⟧"
                return "\(prefix)\(mark)\(suffix)"
            }
            if let selected, !selected.isEmpty {
                return value + "\nSelected text: " + selected
            }
            return value
        }

        private static func selectedRange(_ element: AXUIElement) -> NSRange? {
            guard let v = cuRawAttribute(element, name: kAXSelectedTextRangeAttribute as String),
                let ax = cuAXValue(from: v), AXValueGetType(ax) == .cfRange
            else { return nil }
            var r = CFRange()
            guard AXValueGetValue(ax, .cfRange, &r), r.location >= 0, r.length >= 0,
                r.location < Int.max - r.length
            else { return nil }
            return NSRange(location: r.location, length: r.length)
        }

        private static func windowOf(_ element: AXUIElement) -> AXUIElement? {
            cuRawAttribute(element, name: kAXWindowAttribute as String).flatMap(cuAXElement)
        }

        private static func secure(_ element: AXUIElement) -> Bool {
            let subrole: String? = cuAttribute(element, name: kAXSubroleAttribute as String)
            return subrole == "AXSecureTextField" || cuBoolAttribute(element, name: "AXProtectedContent") == true
        }

        // Use only per-element timeouts. A global AX timeout affects typing and paste.
        private static func limitIPC(_ element: AXUIElement) {
            AXUIElementSetMessagingTimeout(element, 0.18)
        }

        static func focusedWindowID(pid: pid_t) -> CGWindowID? {
            guard AXIsProcessTrusted() else { return nil }
            let app = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(app, 0.035)
            guard let window = cuRawAttribute(app, name: kAXFocusedWindowAttribute as String).flatMap(cuAXElement)
            else { return nil }
            AXUIElementSetMessagingTimeout(window, 0.035)
            return AXWindowIDResolver.cgWindowID(forAXWindow: window)
        }

        // Some editors return an empty AXValue but implement AXStringForRange.
        // Ask only verified, non-protected text controls and use their UTF-16 size.
        private static func textValue(_ element: AXUIElement, raw: Any?, role: String) -> String {
            let simple = (raw as? String) ?? (raw as? NSAttributedString)?.string ?? ""
            guard role == "AXTextArea" || role == "AXTextField" || role == "AXComboBox",
                let count = cuRawAttribute(element, name: kAXNumberOfCharactersAttribute as String) as? Int,
                count > simple.utf16.count, count < Int.max
            else { return simple }
            var range = CFRange(location: 0, length: count)
            guard let request = AXValueCreate(.cfRange, &range) else { return simple }
            var result: CFTypeRef?
            guard
                AXUIElementCopyParameterizedAttributeValue(
                    element, kAXStringForRangeParameterizedAttribute as CFString,
                    request, &result) == .success,
                let content = result as? String, content.utf16.count >= simple.utf16.count
            else { return simple }
            return content
        }

        static func read(_ target: Target) -> Result {
            guard !Task.isCancelled else { return .expired }
            guard !IsSecureEventInputEnabled() else { return .restricted }
            guard AXIsProcessTrusted() else { return .unreadable }
            let app = AXUIElementCreateApplication(target.pid)
            limitIPC(app)
            let focusedWindow = cuRawAttribute(app, name: kAXFocusedWindowAttribute as String).flatMap(cuAXElement)
            let focused = cuRawAttribute(app, name: kAXFocusedUIElementAttribute as String).flatMap(cuAXElement)
            if let focused {
                limitIPC(focused)
                if secure(focused) { return .restricted }
            }
            // Never replace a stale ID with another front window of the same app.
            if let focusedWindow, let id = AXWindowIDResolver.cgWindowID(forAXWindow: focusedWindow),
                id != target.window
            {
                return .expired
            }
            let windows = mergeAXWindowCandidates(
                listedWindows: cuElements(from: cuRawAttribute(app, name: kAXWindowsAttribute as String)),
                focusedWindow: focusedWindow,
                mainWindow: cuRawAttribute(app, name: kAXMainWindowAttribute as String).flatMap(cuAXElement)
            )
            guard
                let window = windows.first(where: {
                    AXWindowIDResolver.cgWindowID(forAXWindow: $0) == target.window
                })
            else { return .unreadable }
            limitIPC(window)
            if let focused, let owner = windowOf(focused), !CFEqual(owner, window) { return .expired }
            return flattenTree(app: app, window: window, focused: focused, target: target)
        }

        private static let fields = [
            "AXRole", "AXSubrole", "AXHidden", "AXProtectedContent", "AXTitle",
            "AXDescription", "AXValue", "AXChildren", "AXPlaceholderValue", "AXFocused",
        ]

        // One batched AX call per node, rather than a separate synchronous
        // round trip for every property. Local CF/NSNull errors are omitted.
        private static func attributes(_ element: AXUIElement) -> [String: Any] {
            var raw: CFArray?
            let error = AXUIElementCopyMultipleAttributeValues(element, fields as CFArray, [], &raw)
            guard error == .success, let items = raw as? [Any], items.count == fields.count else {
                return [:]
            }
            var values = [String: Any]()
            for (key, value) in zip(fields, items) {
                if value is NSNull { continue }
                if let ax = cuAXValue(from: value), AXValueGetType(ax) == .axError { continue }
                values[key] = value
            }
            return values
        }

        private static func flattenTree(
            app: AXUIElement, window: AXUIElement, focused: AXUIElement?, target: Target
        ) -> Result {
            var lastProgress = ContinuousClock.now
            var stack: [(AXUIElement, Int)] = [(window, 0)]
            var visited = Set<AXUIElement>()
            var rows = [String]()
            var hasContent = false
            var sawProtected = false
            var focusHasRange = false
            let windowTitle = cuTitle(window)
            var focusLine: String?
            while let (element, depth) = stack.popLast() {
                guard !Task.isCancelled, lastProgress.duration(to: .now) < .seconds(5) else { return .expired }
                guard visited.insert(element).inserted else { continue }
                limitIPC(element)
                let attrs = attributes(element)
                if attrs.isEmpty { continue }
                lastProgress = .now
                let isFocus = focused.map { CFEqual(element, $0) } == true || attrs["AXFocused"] as? Bool == true
                let role = attrs["AXRole"] as? String ?? "AXUnknown"
                let subrole = attrs["AXSubrole"] as? String
                if role == "AXSecureTextField" || subrole == "AXSecureTextField"
                    || (attrs["AXProtectedContent"] as? Bool) == true
                {
                    if isFocus || depth == 0 { return .restricted }
                    sawProtected = true
                    continue
                }
                if depth > 0 && (attrs["AXHidden"] as? Bool) == true && !isFocus { continue }
                if depth > 0 && role == "AXWindow" { continue }
                var children = cuElements(from: attrs["AXChildren"])
                if ["AXList", "AXTable", "AXOutline"].contains(role) {
                    // Unlike the computer-control path, keep rows outside the viewport.
                    let allRows = cuElements(from: cuRawAttribute(element, name: kAXRowsAttribute as String))
                    children.append(contentsOf: allRows)
                    if children.isEmpty {
                        children = cuElements(from: cuRawAttribute(element, name: "AXVisibleRows"))
                    }
                }
                for child in children.reversed() { stack.append((child, depth + 1)) }
                let value = textValue(element, raw: attrs["AXValue"], role: role)
                let info = ["AXTitle", "AXDescription", "AXPlaceholderValue"].compactMap { attrs[$0] as? String }
                var parts = [String]()
                for s in info where !s.isEmpty && s != value && !parts.contains(s) { parts.append(s) }
                if isFocus && !focusHasRange {
                    let range = selectedRange(element)
                    focusHasRange = range != nil
                    let selected: String? = cuAttribute(element, name: kAXSelectedTextAttribute as String)
                    let marked = focusText(value: value, selection: range, selected: selected)
                    if !marked.isEmpty { parts.append(marked) }
                    if let previous = focusLine, !previous.isEmpty { rows.append(previous) }
                    if selected?.isEmpty == false { hasContent = true }
                    focusLine = "Focus [\(role)] " + parts.joined(separator: " · ")
                } else if !value.isEmpty {
                    parts.append(value)
                }
                if depth > 0
                    && (!value.isEmpty
                        || (!info.allSatisfy(\.isEmpty)
                            && ![
                                "AXWindow", "AXButton", "AXToolbar", "AXMenuBarItem", "AXMenuItem", "AXScrollBar",
                                "AXGroup",
                            ].contains(role)))
                {
                    hasContent = true
                }
                if !isFocus && depth > 0 && !parts.isEmpty {
                    let indent = String(repeating: "  ", count: min(depth - 1, 32))
                    rows.append(indent + role + " " + parts.joined(separator: " · "))
                }
            }
            // WebKit may expose focus only after walking its first document.
            // Recheck the focused field only, never traverse a different window.
            if !focusHasRange,
                let field = cuRawAttribute(app, name: kAXFocusedUIElementAttribute as String).flatMap(cuAXElement)
            {
                limitIPC(field)
                guard !secure(field) else { return .restricted }
                if let owner = windowOf(field) {
                    guard CFEqual(owner, window) else { return .expired }
                    let role: String = cuAttribute(field, name: kAXRoleAttribute as String) ?? ""
                    let value = textValue(
                        field, raw: cuRawAttribute(field, name: kAXValueAttribute as String), role: role)
                    let selected: String? = cuAttribute(field, name: kAXSelectedTextAttribute as String)
                    let range = selectedRange(field)
                    let marked = focusText(value: value, selection: range, selected: selected)
                    if !marked.isEmpty && (focusLine == nil || range != nil) { focusLine = "Focus " + marked }
                    if !value.isEmpty || selected?.isEmpty == false { hasContent = true }
                }
            }
            guard !Task.isCancelled, !IsSecureEventInputEnabled() else { return .restricted }
            guard hasContent else { return sawProtected ? .restricted : .unreadable }
            var lines = ["App: " + target.name, "Window: " + windowTitle]
            if let focusLine { lines.append(focusLine) }
            lines.append(contentsOf: rows)
            return .text(lines.joined(separator: "\n"))
        }
    }
#endif

import AppKit
import WebKit

@main struct WebFixture {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let window = NSWindow(
            contentRect: NSMakeRect(56, 130, 550, 310), styleMask: [.titled, .closable], backing: .buffered,
            defer: false)
        window.title = "TypeX – web test"
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let web = WKWebView(frame: NSMakeRect(0, 0, 550, 310), configuration: config)
        window.contentView = web
        let body =
            "<p>WEB_FIRST_546</p>" + String(repeating: "<p>中文长对话 Test screen content</p>", count: 320)
            + "<p>WEB_LAST_961</p><textarea id='t'>NOVA-WEB-08</textarea><script>onload=()=>{let t=document.querySelector('#t'); t.focus();t.setSelectionRange(11,11);window.scrollTo(0,document.body.scrollHeight)}</script>"
        web.loadHTMLString("<html><meta charset='utf-8'><body>" + body + "</body></html>", baseURL: nil)
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps: true)
        window.makeFirstResponder(web)
        // Wait for navigation, document layout and the actual textarea, not a
        // fixed number of milliseconds after launching a cold WebKit process.
        Task { @MainActor in
            for _ in 0..<75 {
                try? await Task.sleep(for: .milliseconds(120))
                guard !web.isLoading else { continue }
                let script = """
                    (() => {
                        const e = document.querySelector('#t');
                        if (document.readyState !== 'complete' || !e || document.querySelectorAll('p').length !== 322) return false;
                        e.focus(); e.setSelectionRange(11,11);
                        window.scrollTo(0,document.body.scrollHeight);
                        return document.documentElement.scrollHeight > 3000;
                    })()
                    """
                if let ready = try? await web.evaluateJavaScript(script) as? Bool, ready {
                    window.makeFirstResponder(web)
                    web.layoutSubtreeIfNeeded()
                    try? await Task.sleep(for: .milliseconds(450))
                    print("\(getpid()) \(window.windowNumber) web")
                    fflush(nil)
                    return
                }
            }
            print("web-fixture-not-ready")
            fflush(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { app.terminate(nil) }
        app.run()
        withExtendedLifetime(window) {}
    }
}

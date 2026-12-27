import Cocoa
import WebKit
import TubeStreamCore

@MainActor
final class PopupWindowController: NSWindowController, NSWindowDelegate {
    let webView: WKWebView
    var onClose: ((PopupWindowController) -> Void)?

    init(configuration: WKWebViewConfiguration, parentWindow: NSWindow?) {
        self.webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 680), configuration: configuration)
        self.webView.customUserAgent = kSafariUserAgent

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 680),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sign In — TubeStream"
        window.contentView = self.webView
        window.isReleasedWhenClosed = false
        if let parent = parentWindow {
            let f = parent.frame
            window.setFrameOrigin(NSPoint(x: f.midX - 260, y: f.midY - 340))
        } else {
            window.center()
        }

        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowWillClose(_ notification: Notification) {
        onClose?(self)
    }
}

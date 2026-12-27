import Cocoa
import TubeStreamCore

@MainActor
final class QuickSearchPanelController: NSWindowController, NSTextFieldDelegate {
    private let searchField = NSTextField()
    var onSubmit: ((String) -> Void)?

    init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 64),
            styleMask: [.titled, .closable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "Quick Search — TubeStream"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.backgroundColor = NSColor(srgbRed: 0.10, green: 0.10, blue: 0.12, alpha: 0.98)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.center()

        super.init(window: panel)
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupUI() {
        guard let content = window?.contentView else { return }

        searchField.placeholderString = "Search YouTube, or paste a link and press Return..."
        searchField.font = NSFont.systemFont(ofSize: 15)
        searchField.bezelStyle = .roundedBezel
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(searchField)

        let goBtn = NSButton(title: "Go", target: self, action: #selector(submitSearch))
        goBtn.bezelStyle = .rounded
        goBtn.keyEquivalent = "\r"
        goBtn.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(goBtn)

        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            searchField.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            searchField.heightAnchor.constraint(equalToConstant: 32),

            goBtn.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 10),
            goBtn.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            goBtn.centerYAnchor.constraint(equalTo: searchField.centerYAnchor)
        ])
    }

    func open(relativeTo parent: NSWindow?) {
        searchField.stringValue = ""
        if let p = parent {
            let f = p.frame
            window?.setFrameOrigin(NSPoint(x: f.midX - 260, y: f.midY + 80))
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(searchField)
    }

    @objc private func submitSearch() {
        let q = searchField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { close(); return }
        close()
        onSubmit?(q)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            close()
            return true
        }
        return false
    }
}

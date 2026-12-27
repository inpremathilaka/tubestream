import Cocoa
import TubeStreamCore

@MainActor
final class QuickSearchPanelController: NSWindowController, NSTextFieldDelegate {
    private let searchField = NSTextField()
    private let targetControl = NSSegmentedControl(labels: ["YouTube", "YouTube Music"], trackingMode: .selectOne, target: nil, action: nil)
    var onSubmit: ((String, ServiceTab) -> Void)?

    init() {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 108),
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

        searchField.placeholderString = "Search YouTube / Music, or paste a link and press Return..."
        searchField.font = NSFont.systemFont(ofSize: 15)
        searchField.bezelStyle = .roundedBezel
        searchField.delegate = self
        searchField.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(searchField)

        targetControl.selectedSegment = 0
        targetControl.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(targetControl)

        let goBtn = NSButton(title: "Go", target: self, action: #selector(submitSearch))
        goBtn.bezelStyle = .rounded
        goBtn.keyEquivalent = "\r"
        goBtn.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(goBtn)

        NSLayoutConstraint.activate([
            searchField.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
            searchField.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            searchField.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            searchField.heightAnchor.constraint(equalToConstant: 32),

            targetControl.topAnchor.constraint(equalTo: searchField.bottomAnchor, constant: 10),
            targetControl.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),

            goBtn.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            goBtn.centerYAnchor.constraint(equalTo: targetControl.centerYAnchor)
        ])
    }

    func open(defaultTab: ServiceTab, relativeTo parent: NSWindow?) {
        targetControl.selectedSegment = defaultTab.rawValue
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
        let tab = ServiceTab(rawValue: targetControl.selectedSegment) ?? .youtube
        close()
        onSubmit?(q, tab)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            close()
            return true
        }
        return false
    }
}

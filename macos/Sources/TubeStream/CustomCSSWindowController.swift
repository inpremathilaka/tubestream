import Cocoa
import TubeStreamCore

@MainActor
final class CustomCSSWindowController: NSWindowController {
    private let textView = NSTextView()
    var onSaveCSS: ((String) -> Void)?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 400),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Custom CSS — TubeStream"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        setupUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupUI() {
        guard let content = window?.contentView else { return }

        let hint = NSTextField(labelWithString: "Add custom CSS rules injected into YouTube & YouTube Music:")
        hint.font = NSFont.systemFont(ofSize: 12)
        hint.textColor = .secondaryLabelColor
        hint.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(hint)

        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        scroll.translatesAutoresizingMaskIntoConstraints = false

        textView.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isRichText = false
        textView.backgroundColor = NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1.0)
        textView.textColor = .labelColor
        textView.string = AppSettings.shared.customCSS
        textView.autoresizingMask = [.width]
        scroll.documentView = textView
        content.addSubview(scroll)

        let clearBtn = NSButton(title: "Clear", target: self, action: #selector(clearCSS))
        clearBtn.bezelStyle = .rounded
        clearBtn.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(clearBtn)

        let applyBtn = NSButton(title: "Apply & Save", target: self, action: #selector(applyCSS))
        applyBtn.bezelStyle = .rounded
        applyBtn.keyEquivalent = "\r"
        applyBtn.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(applyBtn)

        NSLayoutConstraint.activate([
            hint.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            hint.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            hint.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),

            scroll.topAnchor.constraint(equalTo: hint.bottomAnchor, constant: 8),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            scroll.bottomAnchor.constraint(equalTo: applyBtn.topAnchor, constant: -12),

            applyBtn.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            applyBtn.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12),

            clearBtn.trailingAnchor.constraint(equalTo: applyBtn.leadingAnchor, constant: -8),
            clearBtn.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -12)
        ])
    }

    func refreshText() {
        textView.string = AppSettings.shared.customCSS
    }

    @objc private func clearCSS() {
        textView.string = ""
        onSaveCSS?("")
    }

    @objc private func applyCSS() {
        onSaveCSS?(textView.string)
    }
}

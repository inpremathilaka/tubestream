import Cocoa

// MARK: - Timestamped Bookmark Model & Store

struct VideoBookmark: Codable, Identifiable {
    let id: UUID
    let title: String
    let urlString: String
    let timestampSeconds: Int
    let note: String
    let tabRawValue: Int
    let createdAt: Date

    var formattedTime: String {
        let h = timestampSeconds / 3600
        let m = (timestampSeconds % 3600) / 60
        let s = timestampSeconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
    }

    var jumpURL: URL? {
        guard var comps = URLComponents(string: urlString) else { return URL(string: urlString) }
        var items = comps.queryItems ?? []
        items.removeAll { $0.name == "t" }
        if timestampSeconds > 0 {
            items.append(URLQueryItem(name: "t", value: "\(timestampSeconds)s"))
        }
        comps.queryItems = items.isEmpty ? nil : items
        return comps.url
    }
}

@MainActor
final class BookmarkStore {
    static let shared = BookmarkStore()
    private let key = "TubeStreamBookmarksV1"
    private(set) var bookmarks: [VideoBookmark] = []
    var onChange: (() -> Void)?

    private init() {
        load()
    }

    func add(title: String, urlString: String, seconds: Int, note: String, tab: ServiceTab) {
        let bm = VideoBookmark(
            id: UUID(),
            title: title,
            urlString: urlString,
            timestampSeconds: max(0, seconds),
            note: note,
            tabRawValue: tab.rawValue,
            createdAt: Date()
        )
        bookmarks.insert(bm, at: 0)
        save()
    }

    func remove(id: UUID) {
        bookmarks.removeAll { $0.id == id }
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([VideoBookmark].self, from: data) else { return }
        bookmarks = decoded
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            UserDefaults.standard.set(data, forKey: key)
        }
        onChange?()
    }
}

// MARK: - Bookmarks Manager Window

@MainActor
final class BookmarksWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let emptyLabel = NSTextField(labelWithString: "No saved bookmarks yet. Press ⌘B while watching a video to bookmark a timestamp.")
    var onOpenBookmark: ((VideoBookmark) -> Void)?

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 420),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 420, height: 280)
        window.title = "Timestamped Bookmarks — TubeStream"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        setupUI()
        BookmarkStore.shared.onChange = { [weak self] in self?.reload() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func setupUI() {
        guard let content = window?.contentView else { return }
        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("BookmarkCol"))
        col.resizingMask = .autoresizingMask
        tableView.addTableColumn(col)
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.rowHeight = 62
        tableView.selectionHighlightStyle = .none
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(rowDoubleClicked)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(scrollView)

        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.font = NSFont.systemFont(ofSize: 13)
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(emptyLabel)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
            scrollView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10),
            scrollView.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10),
            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),
            emptyLabel.widthAnchor.constraint(lessThanOrEqualTo: scrollView.widthAnchor, constant: -32)
        ])
        reload()
    }

    func reload() {
        emptyLabel.isHidden = !BookmarkStore.shared.bookmarks.isEmpty
        tableView.reloadData()
    }

    @objc private func rowDoubleClicked() {
        let row = tableView.clickedRow
        let list = BookmarkStore.shared.bookmarks
        guard row >= 0 && row < list.count else { return }
        onOpenBookmark?(list[row])
    }

    @objc private func openRow(_ sender: NSButton) {
        let list = BookmarkStore.shared.bookmarks
        guard sender.tag >= 0 && sender.tag < list.count else { return }
        onOpenBookmark?(list[sender.tag])
    }

    @objc private func deleteRow(_ sender: NSButton) {
        let list = BookmarkStore.shared.bookmarks
        guard sender.tag >= 0 && sender.tag < list.count else { return }
        BookmarkStore.shared.remove(id: list[sender.tag].id)
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        BookmarkStore.shared.bookmarks.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let bm = BookmarkStore.shared.bookmarks[row]
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: tableView.bounds.width, height: 60))

        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0).cgColor
        card.layer?.cornerRadius = 9
        card.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(card)

        let titleLbl = NSTextField(labelWithString: "[\(bm.formattedTime)] \(bm.title)")
        titleLbl.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLbl.lineBreakMode = .byTruncatingTail
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLbl)

        let noteLbl = NSTextField(labelWithString: bm.note.isEmpty ? "Double-click to jump to \(bm.formattedTime)" : bm.note)
        noteLbl.font = NSFont.systemFont(ofSize: 11)
        noteLbl.textColor = .secondaryLabelColor
        noteLbl.lineBreakMode = .byTruncatingTail
        noteLbl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(noteLbl)

        let playBtn = NSButton(image: NSImage(systemSymbolName: "play.fill", accessibilityDescription: "Jump")!, target: self, action: #selector(openRow(_:)))
        playBtn.bezelStyle = .texturedRounded
        playBtn.tag = row
        playBtn.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(playBtn)

        let delBtn = NSButton(image: NSImage(systemSymbolName: "trash", accessibilityDescription: "Delete")!, target: self, action: #selector(deleteRow(_:)))
        delBtn.bezelStyle = .texturedRounded
        delBtn.tag = row
        delBtn.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(delBtn)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: cell.topAnchor, constant: 3),
            card.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -3),
            card.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            card.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),

            delBtn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
            delBtn.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            playBtn.trailingAnchor.constraint(equalTo: delBtn.leadingAnchor, constant: -6),
            playBtn.centerYAnchor.constraint(equalTo: card.centerYAnchor),

            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 9),
            titleLbl.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            titleLbl.trailingAnchor.constraint(equalTo: playBtn.leadingAnchor, constant: -8),

            noteLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 3),
            noteLbl.leadingAnchor.constraint(equalTo: titleLbl.leadingAnchor),
            noteLbl.trailingAnchor.constraint(equalTo: titleLbl.trailingAnchor)
        ])

        return cell
    }
}

// MARK: - Custom CSS Editor Window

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

// MARK: - Spotlight-Style Quick Search Palette (⌘K)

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

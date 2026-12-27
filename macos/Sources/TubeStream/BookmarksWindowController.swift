import Cocoa
import TubeStreamCore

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

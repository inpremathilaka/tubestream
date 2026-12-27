import Cocoa
import TubeStreamCore

@MainActor
final class DownloadItem {
    let id = UUID()
    var title: String
    let urlString: String
    let optionLabel: String
    var status: DownloadStatus
    var progress: Double
    var detailText: String
    var filePath: String?
    var fileSizeText: String
    let createdAt: Date
    var process: Process?

    init(
        title: String,
        urlString: String,
        optionLabel: String,
        status: DownloadStatus,
        progress: Double = 0,
        detailText: String = "Starting...",
        filePath: String? = nil,
        fileSizeText: String = "",
        createdAt: Date = Date()
    ) {
        self.title = title
        self.urlString = urlString
        self.optionLabel = optionLabel
        self.status = status
        self.progress = progress
        self.detailText = detailText
        self.filePath = filePath
        self.fileSizeText = fileSizeText
        self.createdAt = createdAt
    }

    var isOngoing: Bool {
        status == .downloading || status == .processing
    }
}

@MainActor
final class DownloadsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {

    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let emptyLabel = NSTextField(labelWithString: "No downloads yet. Open a video and press ⌘D to download.")
    private let summaryLabel = NSTextField(labelWithString: "0 downloads")
    private let filterControl = NSSegmentedControl(labels: ["All", "Ongoing", "Completed"], trackingMode: .selectOne, target: nil, action: nil)

    private var filteredItems: [DownloadItem] {
        let all = MediaDownloader.shared.items
        switch filterControl.selectedSegment {
        case 1: return all.filter { $0.isOngoing }
        case 2: return all.filter { !$0.isOngoing }
        default: return all
        }
    }

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 460),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 460, height: 320)
        window.title = "Downloads — TubeStream"
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(srgbRed: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        guard let contentView = window?.contentView else { return }

        let topBar = NSView()
        topBar.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(topBar)

        filterControl.selectedSegment = 0
        filterControl.target = self
        filterControl.action = #selector(filterChanged)
        filterControl.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(filterControl)

        let refreshBtn = NSButton(title: "Refresh", target: self, action: #selector(refreshDiskList))
        refreshBtn.bezelStyle = .rounded
        refreshBtn.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(refreshBtn)

        let col = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("DownloadCol"))
        col.resizingMask = .autoresizingMask
        tableView.addTableColumn(col)
        tableView.headerView = nil
        tableView.backgroundColor = .clear
        tableView.rowHeight = 72
        tableView.selectionHighlightStyle = .none
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(rowDoubleClicked)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.drawsBackground = false
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(scrollView)

        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.font = NSFont.systemFont(ofSize: 13)
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(emptyLabel)

        let footerBar = NSView()
        footerBar.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(footerBar)

        summaryLabel.textColor = .secondaryLabelColor
        summaryLabel.font = NSFont.systemFont(ofSize: 12)
        summaryLabel.translatesAutoresizingMaskIntoConstraints = false
        footerBar.addSubview(summaryLabel)

        let openFolderBtn = NSButton(title: "Open Folder", target: self, action: #selector(openFolder))
        openFolderBtn.bezelStyle = .rounded
        openFolderBtn.translatesAutoresizingMaskIntoConstraints = false
        footerBar.addSubview(openFolderBtn)

        let clearBtn = NSButton(title: "Clear Completed", target: self, action: #selector(clearFinished))
        clearBtn.bezelStyle = .rounded
        clearBtn.translatesAutoresizingMaskIntoConstraints = false
        footerBar.addSubview(clearBtn)

        NSLayoutConstraint.activate([
            topBar.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
            topBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            topBar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            topBar.heightAnchor.constraint(equalToConstant: 30),

            filterControl.leadingAnchor.constraint(equalTo: topBar.leadingAnchor),
            filterControl.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            refreshBtn.trailingAnchor.constraint(equalTo: topBar.trailingAnchor),
            refreshBtn.centerYAnchor.constraint(equalTo: topBar.centerYAnchor),

            scrollView.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 8),
            scrollView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 10),
            scrollView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -10),
            scrollView.bottomAnchor.constraint(equalTo: footerBar.topAnchor, constant: -8),

            emptyLabel.centerXAnchor.constraint(equalTo: scrollView.centerXAnchor),
            emptyLabel.centerYAnchor.constraint(equalTo: scrollView.centerYAnchor),

            footerBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
            footerBar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
            footerBar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
            footerBar.heightAnchor.constraint(equalToConstant: 30),

            summaryLabel.leadingAnchor.constraint(equalTo: footerBar.leadingAnchor),
            summaryLabel.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor),

            openFolderBtn.trailingAnchor.constraint(equalTo: footerBar.trailingAnchor),
            openFolderBtn.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor),

            clearBtn.trailingAnchor.constraint(equalTo: openFolderBtn.leadingAnchor, constant: -8),
            clearBtn.centerYAnchor.constraint(equalTo: footerBar.centerYAnchor)
        ])
    }

    func reloadData() {
        let items = filteredItems
        emptyLabel.isHidden = !items.isEmpty
        let activeCount = MediaDownloader.shared.activeCount
        let totalCount = MediaDownloader.shared.items.count
        if activeCount > 0 {
            summaryLabel.stringValue = "\(activeCount) ongoing • \(totalCount) total"
        } else {
            summaryLabel.stringValue = "\(totalCount) download\(totalCount == 1 ? "" : "s")"
        }
        tableView.reloadData()
    }

    @objc private func filterChanged() { reloadData() }
    @objc private func refreshDiskList() {
        MediaDownloader.shared.loadExistingDownloadsFromDisk()
        reloadData()
    }
    @objc private func openFolder() {
        NSWorkspace.shared.open(MediaDownloader.shared.downloadsDirectory)
    }
    @objc private func clearFinished() {
        MediaDownloader.shared.clearFinishedFromList()
        reloadData()
    }

    @objc private func rowDoubleClicked() {
        let row = tableView.clickedRow
        guard row >= 0 && row < filteredItems.count else { return }
        let item = filteredItems[row]
        if let path = item.filePath, FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
        }
    }

    @objc private func actionButtonClicked(_ sender: NSButton) {
        let row = sender.tag
        guard row >= 0 && row < filteredItems.count else { return }
        let item = filteredItems[row]
        if item.isOngoing {
            MediaDownloader.shared.cancelDownload(item)
        } else if let path = item.filePath, FileManager.default.fileExists(atPath: path) {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
        } else {
            NSWorkspace.shared.open(MediaDownloader.shared.downloadsDirectory)
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        filteredItems.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = filteredItems[row]
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: tableView.bounds.width, height: 70))

        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0).cgColor
        card.layer?.cornerRadius = 10
        card.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(card)

        let iconView = NSImageView()
        let symbolName: String
        let tint: NSColor
        switch item.status {
        case .downloading, .processing:
            symbolName = "arrow.down.circle.fill"
            tint = .systemBlue
        case .completed:
            symbolName = item.optionLabel.contains("MP3") || item.optionLabel.contains("M4A") ? "music.note" : "film.fill"
            tint = .systemGreen
        case .failed:
            symbolName = "exclamationmark.triangle.fill"
            tint = .systemRed
        case .cancelled:
            symbolName = "xmark.circle"
            tint = .secondaryLabelColor
        }
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)
        iconView.contentTintColor = tint
        iconView.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(iconView)

        let titleLbl = NSTextField(labelWithString: item.title)
        titleLbl.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLbl.textColor = .labelColor
        titleLbl.lineBreakMode = .byTruncatingTail
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLbl)

        let subText = item.fileSizeText.isEmpty
            ? "[\(item.optionLabel)]  \(item.detailText)"
            : "[\(item.optionLabel)]  \(item.fileSizeText) • \(item.detailText)"
        let subLbl = NSTextField(labelWithString: subText)
        subLbl.font = NSFont.systemFont(ofSize: 11)
        subLbl.textColor = .secondaryLabelColor
        subLbl.lineBreakMode = .byTruncatingTail
        subLbl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(subLbl)

        let actionBtn = NSButton()
        actionBtn.bezelStyle = .texturedRounded
        actionBtn.tag = row
        actionBtn.target = self
        actionBtn.action = #selector(actionButtonClicked(_:))
        actionBtn.translatesAutoresizingMaskIntoConstraints = false
        if item.isOngoing {
            actionBtn.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "Cancel")
            actionBtn.toolTip = "Cancel Download"
        } else {
            actionBtn.image = NSImage(systemSymbolName: "folder", accessibilityDescription: "Reveal in Finder")
            actionBtn.toolTip = "Reveal in Finder"
        }
        card.addSubview(actionBtn)

        let progressBar = NSProgressIndicator()
        progressBar.style = .bar
        progressBar.isIndeterminate = (item.status == .processing || item.progress <= 0.1)
        progressBar.minValue = 0
        progressBar.maxValue = 100
        progressBar.doubleValue = item.progress
        progressBar.isHidden = !item.isOngoing
        if item.isOngoing && progressBar.isIndeterminate {
            progressBar.startAnimation(nil)
        }
        progressBar.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(progressBar)

        NSLayoutConstraint.activate([
            card.topAnchor.constraint(equalTo: cell.topAnchor, constant: 4),
            card.bottomAnchor.constraint(equalTo: cell.bottomAnchor, constant: -4),
            card.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 4),
            card.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -4),

            iconView.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 12),
            iconView.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 24),
            iconView.heightAnchor.constraint(equalToConstant: 24),

            actionBtn.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -12),
            actionBtn.centerYAnchor.constraint(equalTo: card.centerYAnchor),
            actionBtn.widthAnchor.constraint(equalToConstant: 32),

            titleLbl.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            titleLbl.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 10),
            titleLbl.trailingAnchor.constraint(equalTo: actionBtn.leadingAnchor, constant: -10),

            subLbl.topAnchor.constraint(equalTo: titleLbl.bottomAnchor, constant: 3),
            subLbl.leadingAnchor.constraint(equalTo: titleLbl.leadingAnchor),
            subLbl.trailingAnchor.constraint(equalTo: titleLbl.trailingAnchor),

            progressBar.topAnchor.constraint(equalTo: subLbl.bottomAnchor, constant: 4),
            progressBar.leadingAnchor.constraint(equalTo: titleLbl.leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: titleLbl.trailingAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 6)
        ])

        return cell
    }
}

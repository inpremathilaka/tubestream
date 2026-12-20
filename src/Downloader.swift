import Cocoa

// MARK: - Download Quality / Format Options

enum DownloadOption: String, CaseIterable {
    case bestMP4 = "best_mp4"
    case q2160 = "2160p"
    case q1440 = "1440p"
    case q1080 = "1080p"
    case q720 = "720p"
    case q480 = "480p"
    case audioMP3 = "mp3"
    case audioM4A = "m4a"

    var label: String {
        switch self {
        case .bestMP4: return "Best Available Video (MP4)"
        case .q2160: return "4K — 2160p (MP4)"
        case .q1440: return "2K — 1440p (MP4)"
        case .q1080: return "Full HD — 1080p (MP4)"
        case .q720: return "HD — 720p (MP4)"
        case .q480: return "SD — 480p (MP4)"
        case .audioMP3: return "Audio Only — MP3 (320kbps)"
        case .audioM4A: return "Audio Only — M4A (Best Audio)"
        }
    }

    var badge: String {
        switch self {
        case .bestMP4: return "Best MP4"
        case .q2160: return "4K MP4"
        case .q1440: return "1440p MP4"
        case .q1080: return "1080p MP4"
        case .q720: return "720p MP4"
        case .q480: return "480p MP4"
        case .audioMP3: return "MP3"
        case .audioM4A: return "M4A"
        }
    }

    var ytdlpArgs: [String] {
        switch self {
        case .bestMP4:
            return ["-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/bv*+ba/b", "--merge-output-format", "mp4"]
        case .q2160:
            return ["-f", "bv*[height<=2160][ext=mp4]+ba[ext=m4a]/bv*[height<=2160]+ba/b[height<=2160]/b", "--merge-output-format", "mp4"]
        case .q1440:
            return ["-f", "bv*[height<=1440][ext=mp4]+ba[ext=m4a]/bv*[height<=1440]+ba/b[height<=1440]/b", "--merge-output-format", "mp4"]
        case .q1080:
            return ["-f", "bv*[height<=1080][ext=mp4]+ba[ext=m4a]/bv*[height<=1080]+ba/b[height<=1080]/b", "--merge-output-format", "mp4"]
        case .q720:
            return ["-f", "bv*[height<=720][ext=mp4]+ba[ext=m4a]/bv*[height<=720]+ba/b[height<=720]/b", "--merge-output-format", "mp4"]
        case .q480:
            return ["-f", "bv*[height<=480][ext=mp4]+ba[ext=m4a]/bv*[height<=480]+ba/b[height<=480]/b", "--merge-output-format", "mp4"]
        case .audioMP3:
            return ["-x", "--audio-format", "mp3", "--audio-quality", "0"]
        case .audioM4A:
            return ["-x", "--audio-format", "m4a", "--audio-quality", "0"]
        }
    }
}

// MARK: - Download Item Model

enum DownloadStatus: Equatable {
    case downloading
    case processing
    case completed
    case failed(String)
    case cancelled
}

@MainActor
final class DownloadItem {
    let id = UUID()
    var title: String
    let urlString: String
    let optionLabel: String
    var status: DownloadStatus
    var progress: Double // 0...100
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

// MARK: - Downloads Manager Window Controller

@MainActor
final class DownloadsWindowController: NSWindowController, NSTableViewDataSource, NSTableViewDelegate {

    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private let emptyLabel = NSTextField(labelWithString: "Thama downloads monawath na. Video ekak open karala ⌘D gahanna.")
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

        // Top Bar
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

        // Table View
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

        // Empty State Label
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.font = NSFont.systemFont(ofSize: 13)
        emptyLabel.alignment = .center
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(emptyLabel)

        // Footer Bar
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

    // MARK: - NSTableViewDataSource & Delegate

    func numberOfRows(in tableView: NSTableView) -> Int {
        return filteredItems.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let item = filteredItems[row]
        let cell = NSView(frame: NSRect(x: 0, y: 0, width: tableView.bounds.width, height: 70))

        // Card container
        let card = NSView()
        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(srgbRed: 0.13, green: 0.13, blue: 0.15, alpha: 1.0).cgColor
        card.layer?.cornerRadius = 10
        card.translatesAutoresizingMaskIntoConstraints = false
        cell.addSubview(card)

        // Icon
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

        // Title
        let titleLbl = NSTextField(labelWithString: item.title)
        titleLbl.font = NSFont.systemFont(ofSize: 13, weight: .semibold)
        titleLbl.textColor = .labelColor
        titleLbl.lineBreakMode = .byTruncatingTail
        titleLbl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(titleLbl)

        // Badge + Detail
        let subText = item.fileSizeText.isEmpty
            ? "[\(item.optionLabel)]  \(item.detailText)"
            : "[\(item.optionLabel)]  \(item.fileSizeText) • \(item.detailText)"
        let subLbl = NSTextField(labelWithString: subText)
        subLbl.font = NSFont.systemFont(ofSize: 11)
        subLbl.textColor = .secondaryLabelColor
        subLbl.lineBreakMode = .byTruncatingTail
        subLbl.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(subLbl)

        // Action Button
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

        // Progress Bar (only when ongoing)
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

// MARK: - Media Downloader Engine

@MainActor
final class MediaDownloader {
    static let shared = MediaDownloader()

    private let lastOptionKey = "TubeStreamLastDownloadOption"
    private(set) var items: [DownloadItem] = []
    private var windowController: DownloadsWindowController?
    var onDownloadsChanged: (() -> Void)?

    var downloadsDirectory: URL {
        let dir = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!
            .appendingPathComponent("TubeStream", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    var activeCount: Int {
        items.filter { $0.isOngoing }.count
    }

    private init() {
        loadExistingDownloadsFromDisk()
    }

    func showDownloadsWindow() {
        if windowController == nil {
            windowController = DownloadsWindowController()
        }
        windowController?.reloadData()
        windowController?.showWindow(nil)
        windowController?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func loadExistingDownloadsFromDisk() {
        let fm = FileManager.default
        let dir = downloadsDirectory
        guard let urls = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let existingPaths = Set(items.compactMap { $0.filePath })
        let mediaExts = Set(["mp4", "mkv", "webm", "mp3", "m4a", "opus", "mov"])

        let diskFiles = urls
            .filter { mediaExts.contains($0.pathExtension.lowercased()) }
            .sorted {
                let d1 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d2 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return d1 > d2
            }

        for fileURL in diskFiles where !existingPaths.contains(fileURL.path) {
            let vals = try? fileURL.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
            let sizeStr = vals?.fileSize.map { ByteCountFormatter.string(fromByteCount: Int64($0), countStyle: .file) } ?? ""
            let modDate = vals?.contentModificationDate ?? Date()
            let ext = fileURL.pathExtension.uppercased()
            let item = DownloadItem(
                title: fileURL.deletingPathExtension().lastPathComponent,
                urlString: "",
                optionLabel: ext,
                status: .completed,
                progress: 100,
                detailText: "Saved in Downloads/TubeStream",
                filePath: fileURL.path,
                fileSizeText: sizeStr,
                createdAt: modDate
            )
            items.append(item)
        }
        notifyChanged()
    }

    func clearFinishedFromList() {
        items.removeAll { !$0.isOngoing }
        notifyChanged()
    }

    func cancelDownload(_ item: DownloadItem) {
        if let proc = item.process, proc.isRunning {
            proc.terminate()
        }
        item.status = .cancelled
        item.detailText = "Cancelled"
        notifyChanged()
    }

    private func findBinary(_ name: String) -> String? {
        let candidates = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            return path
        }
        return nil
    }

    func promptAndDownload(url: URL, suggestedTitle: String?, parentWindow: NSWindow?, onToast: @escaping (String) -> Void) {
        guard let ytdlpPath = findBinary("yt-dlp") else {
            let alert = NSAlert()
            alert.messageText = "yt-dlp Install Karanna Oni"
            alert.informativeText = "Video/Audio download karanna Terminal eke me command eka eka parak run karanna:\n\nbrew install yt-dlp\n\n(ffmpeg danatamath oyaage Mac eke install wela thiyenawa!)"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Copy Command")
            alert.addButton(withTitle: "Close")
            if alert.runModal() == .alertFirstButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("brew install yt-dlp", forType: .string)
                onToast("Copied: brew install yt-dlp")
            }
            return
        }

        let alert = NSAlert()
        alert.messageText = "Download Video / Audio"
        let cleanTitle = (suggestedTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        alert.informativeText = cleanTitle.isEmpty ? url.absoluteString : cleanTitle
        alert.alertStyle = .informational

        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 86))

        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 56, width: 320, height: 28), pullsDown: false)
        for opt in DownloadOption.allCases {
            popup.addItem(withTitle: opt.label)
        }
        if let savedRaw = UserDefaults.standard.string(forKey: lastOptionKey),
           let idx = DownloadOption.allCases.firstIndex(where: { $0.rawValue == savedRaw }) {
            popup.selectItem(at: idx)
        } else {
            popup.selectItem(at: 3) // Default: 1080p MP4
        }
        accessory.addSubview(popup)

        let playlistCheckbox = NSButton(checkboxWithTitle: "Download entire playlist (if URL has playlist)", target: nil, action: nil)
        playlistCheckbox.frame = NSRect(x: 0, y: 28, width: 320, height: 22)
        playlistCheckbox.state = url.absoluteString.contains("list=") ? .on : .off
        accessory.addSubview(playlistCheckbox)

        let metadataCheckbox = NSButton(checkboxWithTitle: "Embed cover art & ID3 metadata", target: nil, action: nil)
        metadataCheckbox.frame = NSRect(x: 0, y: 4, width: 320, height: 22)
        metadataCheckbox.state = .on
        accessory.addSubview(metadataCheckbox)

        alert.accessoryView = accessory

        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Show Downloads")
        alert.addButton(withTitle: "Cancel")

        let resp = alert.runModal()
        if resp == .alertSecondButtonReturn {
            showDownloadsWindow()
            return
        }
        guard resp == .alertFirstButtonReturn else { return }

        let chosen = DownloadOption.allCases[max(0, popup.indexOfSelectedItem)]
        UserDefaults.standard.set(chosen.rawValue, forKey: lastOptionKey)

        let downloadPlaylist = (playlistCheckbox.state == .on)
        let embedMetadata = (metadataCheckbox.state == .on)

        let displayTitle = cleanTitle.isEmpty ? url.absoluteString : cleanTitle
        let ffmpegDir = findBinary("ffmpeg").map { URL(fileURLWithPath: $0).deletingLastPathComponent().path }

        startDownload(
            ytdlpPath: ytdlpPath,
            ffmpegDir: ffmpegDir,
            url: url,
            title: displayTitle,
            option: chosen,
            downloadPlaylist: downloadPlaylist,
            embedMetadata: embedMetadata,
            onToast: onToast
        )
    }

    private func startDownload(
        ytdlpPath: String,
        ffmpegDir: String?,
        url: URL,
        title: String,
        option: DownloadOption,
        downloadPlaylist: Bool,
        embedMetadata: Bool,
        onToast: @escaping (String) -> Void
    ) {
        let outDir = downloadsDirectory
        let badgeLabel = downloadPlaylist ? "\(option.badge) • Playlist" : option.badge
        let item = DownloadItem(
            title: title,
            urlString: url.absoluteString,
            optionLabel: badgeLabel,
            status: .downloading,
            progress: 0,
            detailText: "Preparing..."
        )
        items.insert(item, at: 0)
        notifyChanged()
        showDownloadsWindow()
        onToast("Download started: \(badgeLabel)")

        let outputTemplate = downloadPlaylist
            ? "\(outDir.path)/%(playlist_title|Playlist)s/%(playlist_index)02d - %(title).100s.%(ext)s"
            : "\(outDir.path)/%(title).120s.%(ext)s"

        var args: [String] = [
            downloadPlaylist ? "--yes-playlist" : "--no-playlist",
            "--newline",
            "--progress",
            "-o", outputTemplate
        ]
        if embedMetadata {
            args += ["--add-metadata", "--embed-thumbnail"]
        }
        if let ffDir = ffmpegDir {
            args += ["--ffmpeg-location", ffDir]
        }
        args += option.ytdlpArgs
        args.append(url.absoluteString)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: ytdlpPath)
        proc.arguments = args

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        item.process = proc

        // Live stdout progress parser
        outPipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            let lines = chunk.components(separatedBy: .newlines)
            Task { @MainActor in
                for line in lines where !line.isEmpty {
                    self.parseYtdlpLine(line, for: item)
                }
            }
        }

        DispatchQueue.global(qos: .userInitiated).async {
            var exitCode: Int32 = -1
            var errText = ""
            do {
                try proc.run()
                proc.waitUntilExit()
                exitCode = proc.terminationStatus
                outPipe.fileHandleForReading.readabilityHandler = nil
                let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                errText = String(data: errData, encoding: .utf8) ?? ""
            } catch {
                outPipe.fileHandleForReading.readabilityHandler = nil
                errText = error.localizedDescription
            }

            Task { @MainActor in
                item.process = nil
                if item.status == .cancelled {
                    self.notifyChanged()
                    return
                }
                if exitCode == 0 {
                    item.status = .completed
                    item.progress = 100
                    item.detailText = "Completed"
                    if let path = item.filePath,
                       let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                       let size = attrs[.size] as? Int64 {
                        item.fileSizeText = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
                    } else {
                        self.loadExistingDownloadsFromDisk()
                    }
                    onToast("Download Complete!")
                } else {
                    let shortErr = errText.trimmingCharacters(in: .whitespacesAndNewlines)
                    let msg = shortErr.isEmpty ? "Error code \(exitCode)" : String(shortErr.prefix(120))
                    item.status = .failed(msg)
                    item.detailText = "Failed: \(msg)"
                    onToast("Download failed")
                }
                self.notifyChanged()
            }
        }
    }

    private func parseYtdlpLine(_ line: String, for item: DownloadItem) {
        // Parse destination file path
        if let range = line.range(of: "[download] Destination: ") {
            let path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            item.filePath = path
            item.title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        } else if let range = line.range(of: "[Merger] Merging formats into \"") {
            var path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if path.hasSuffix("\"") { path.removeLast() }
            item.filePath = path
            item.title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            item.status = .processing
            item.detailText = "Merging video & audio..."
        } else if let range = line.range(of: "[ExtractAudio] Destination: ") {
            let path = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            item.filePath = path
            item.title = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            item.status = .processing
            item.detailText = "Converting audio..."
        } else if line.contains("[download]") && line.contains("%") {
            // Example: [download]  42.3% of   58.24MiB at    4.12MiB/s ETA 00:08
            if let pctRange = line.range(of: #"\d+(\.\d+)?%"#, options: .regularExpression) {
                let pctStr = String(line[pctRange]).replacingOccurrences(of: "%", with: "")
                if let pct = Double(pctStr) {
                    item.progress = pct
                }
            }
            let cleaned = line.replacingOccurrences(of: "[download]", with: "").trimmingCharacters(in: .whitespaces)
            item.status = .downloading
            item.detailText = cleaned
        }
        notifyChanged()
    }

    private func notifyChanged() {
        windowController?.reloadData()
        onDownloadsChanged?()
    }
}

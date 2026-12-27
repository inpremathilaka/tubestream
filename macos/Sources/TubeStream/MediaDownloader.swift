import Cocoa
import TubeStreamCore

@MainActor
final class MediaDownloader {
    static let shared = MediaDownloader()

    private let lastOptionKey = "TubeStreamLastDownloadOption"
    private(set) var items: [DownloadItem] = []
    private var windowController: DownloadsWindowController?
    private var pendingProgressNotify = false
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
        guard URLValidator.isYouTubeURL(url), !url.absoluteString.hasPrefix("-") else {
            onToast("Invalid YouTube URL")
            return
        }

        guard let ytdlpPath = findBinary("yt-dlp") else {
            let alert = NSAlert()
            alert.messageText = "yt-dlp Required"
            alert.informativeText = "To download videos or audio, install yt-dlp and ffmpeg in Terminal:\n\nbrew install yt-dlp ffmpeg"
            alert.alertStyle = .informational
            alert.addButton(withTitle: "Copy Command")
            alert.addButton(withTitle: "Close")
            if alert.runModal() == .alertFirstButtonReturn {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString("brew install yt-dlp ffmpeg", forType: .string)
                onToast("Copied: brew install yt-dlp ffmpeg")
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
            popup.selectItem(at: 3)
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
        guard URLValidator.isYouTubeURL(url), !url.absoluteString.hasPrefix("-") else {
            onToast("Invalid YouTube URL")
            return
        }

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
        args.append("--")
        args.append(url.absoluteString)

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: ytdlpPath)
        proc.arguments = args

        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        item.process = proc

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
        guard let event = YtdlpOutputParser.parse(line: line) else { return }
        switch event {
        case .destination(let path, let title):
            item.filePath = path
            item.title = title
            notifyChanged()
        case .merging(let path, let title):
            item.filePath = path
            item.title = title
            item.status = .processing
            item.detailText = "Merging video & audio..."
            notifyChanged()
        case .extractingAudio(let path, let title):
            item.filePath = path
            item.title = title
            item.status = .processing
            item.detailText = "Converting audio..."
            notifyChanged()
        case .progress(let percent, let detail):
            if let pct = percent {
                item.progress = pct
            }
            item.status = .downloading
            item.detailText = detail
            scheduleProgressNotify()
        }
    }

    private func scheduleProgressNotify() {
        guard !pendingProgressNotify else { return }
        pendingProgressNotify = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            Task { @MainActor in
                guard let self = self else { return }
                self.pendingProgressNotify = false
                self.notifyChanged()
            }
        }
    }

    private func notifyChanged() {
        windowController?.reloadData()
        onDownloadsChanged?()
    }
}

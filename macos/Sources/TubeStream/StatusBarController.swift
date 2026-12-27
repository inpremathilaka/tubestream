import Cocoa
import TubeStreamCore

@MainActor
final class StatusBarController: NSObject {
    private let statusItem: NSStatusItem
    private weak var mainController: MainWindowController?
    private let menu = NSMenu()

    private let nowPlayingItem = NSMenuItem(title: "Not Playing", action: nil, keyEquivalent: "")
    private let playPauseItem = NSMenuItem(title: "Play / Pause", action: #selector(togglePlayPause), keyEquivalent: "")
    private let downloadsManagerItem = NSMenuItem(title: "Downloads Manager", action: #selector(showDownloads), keyEquivalent: "")
    private let sleepStatusItem = NSMenuItem(title: "Sleep Timer: Off", action: nil, keyEquivalent: "")

    init(mainController: MainWindowController) {
        self.mainController = mainController
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "play.circle.fill", accessibilityDescription: "TubeStream")
            button.imagePosition = .imageLeading
        }

        buildMenu()
        statusItem.menu = menu

        mainController.onStatusUpdate = { [weak self] state, sleepText in
            self?.updateStatus(state: state, sleepText: sleepText)
        }
        MediaDownloader.shared.onDownloadsChanged = { [weak self] in
            self?.updateDownloadsBadge()
        }
    }

    private func buildMenu() {
        nowPlayingItem.isEnabled = false
        menu.addItem(nowPlayingItem)
        menu.addItem(.separator())

        playPauseItem.target = self
        menu.addItem(playPauseItem)

        let nextItem = NSMenuItem(title: "Next Track", action: #selector(nextTrack), keyEquivalent: "")
        nextItem.target = self
        menu.addItem(nextItem)

        let prevItem = NSMenuItem(title: "Previous Track", action: #selector(prevTrack), keyEquivalent: "")
        prevItem.target = self
        menu.addItem(prevItem)

        menu.addItem(.separator())

        let ytItem = NSMenuItem(title: "Open YouTube", action: #selector(openYouTube), keyEquivalent: "")
        ytItem.target = self
        menu.addItem(ytItem)

        let musicItem = NSMenuItem(title: "Open YouTube Music", action: #selector(openMusic), keyEquivalent: "")
        musicItem.target = self
        menu.addItem(musicItem)

        let clipItem = NSMenuItem(title: "Open Link from Clipboard", action: #selector(openClipboard), keyEquivalent: "")
        clipItem.target = self
        menu.addItem(clipItem)

        let dlItem = NSMenuItem(title: "Download Current Video / Audio...", action: #selector(downloadCurrent), keyEquivalent: "")
        dlItem.target = self
        menu.addItem(dlItem)

        downloadsManagerItem.target = self
        menu.addItem(downloadsManagerItem)

        menu.addItem(.separator())

        let sleepMenu = NSMenu()
        for mins in [15, 30, 45, 60] {
            let item = NSMenuItem(title: "\(mins) minutes", action: #selector(setSleep(_:)), keyEquivalent: "")
            item.tag = mins
            item.target = self
            sleepMenu.addItem(item)
        }
        sleepMenu.addItem(.separator())
        let cancelSleep = NSMenuItem(title: "Cancel Sleep Timer", action: #selector(cancelSleep), keyEquivalent: "")
        cancelSleep.target = self
        sleepMenu.addItem(cancelSleep)

        sleepStatusItem.submenu = sleepMenu
        menu.addItem(sleepStatusItem)

        menu.addItem(.separator())

        let showItem = NSMenuItem(title: "Show / Hide TubeStream (⌃⌥T)", action: #selector(toggleWindow), keyEquivalent: "")
        showItem.target = self
        menu.addItem(showItem)

        let quitItem = NSMenuItem(title: "Quit TubeStream", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    private func updateStatus(state: NowPlayingState?, sleepText: String?) {
        if let s = state, !s.title.isEmpty {
            let prefix = s.isPlaying ? "▶ " : "❚❚ "
            let displayTitle = s.title.count > 34 ? String(s.title.prefix(33)) + "…" : s.title
            nowPlayingItem.title = "\(prefix)\(displayTitle)"
            playPauseItem.title = s.isPlaying ? "Pause" : "Play"

            if let button = statusItem.button {
                if s.isPlaying {
                    let short = s.title.count > 18 ? String(s.title.prefix(17)) + "…" : s.title
                    button.title = " \(short)"
                } else {
                    button.title = ""
                }
            }
        } else {
            nowPlayingItem.title = "Not Playing"
            playPauseItem.title = "Play / Pause"
            statusItem.button?.title = ""
        }

        if let st = sleepText {
            sleepStatusItem.title = "Sleep Timer (\(st))"
        } else {
            sleepStatusItem.title = "Sleep Timer: Off"
        }
    }

    @objc private func togglePlayPause() { mainController?.togglePlayPause() }
    @objc private func nextTrack() { mainController?.nextTrack() }
    @objc private func prevTrack() { mainController?.previousTrack() }
    @objc private func openYouTube() {
        mainController?.switchToTab(.youtube)
        mainController?.showAndFocusWindow()
    }
    @objc private func openMusic() {
        mainController?.switchToTab(.youtubeMusic)
        mainController?.showAndFocusWindow()
    }
    @objc private func openClipboard() { mainController?.openLinkFromClipboard() }
    private func updateDownloadsBadge() {
        let active = MediaDownloader.shared.activeCount
        downloadsManagerItem.title = active > 0 ? "Downloads Manager (\(active) ongoing)" : "Downloads Manager"
    }
    @objc private func downloadCurrent() {
        mainController?.showAndFocusWindow()
        mainController?.downloadCurrentMedia()
    }
    @objc private func showDownloads() {
        mainController?.showDownloadsManager()
    }
    @objc private func setSleep(_ sender: NSMenuItem) { mainController?.startSleepTimer(minutes: sender.tag) }
    @objc private func cancelSleep() { mainController?.cancelSleepTimer() }
    @objc private func toggleWindow() { mainController?.toggleWindowVisibility() }
}

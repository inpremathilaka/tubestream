import Cocoa
import ServiceManagement
import TubeStreamCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var mainWindowController: MainWindowController?
    var statusBarController: StatusBarController?

    private var launchAtLoginMenuItem: NSMenuItem?
    private var hideShortsMenuItem: NSMenuItem?
    private var focusModeMenuItem: NSMenuItem?
    private var hideCommentsMenuItem: NSMenuItem?
    private var hideSidebarMenuItem: NSMenuItem?
    private var cleanUIMenuItem: NSMenuItem?
    private var audioOnlyMenuItem: NSMenuItem?
    private var dynamicTintMenuItem: NSMenuItem?
    private var autoPauseMenuItem: NSMenuItem?
    private var adSkipMenuItem: NSMenuItem?
    private var themeItems: [UITheme: NSMenuItem] = [:]
    private var eqItems: [EQPreset: NSMenuItem] = [:]
    private var boostItems: [Double: NSMenuItem] = [:]
    private var qualityItems: [VideoQuality: NSMenuItem] = [:]
    private var speedItems: [Double: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = MainWindowController()
        mainWindowController = controller
        statusBarController = StatusBarController(mainController: controller)
        setupMainMenu()
        controller.showAndFocusWindow()
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            Task { @MainActor in
                AppUpdater.shared.checkForUpdates(silent: true) { msg in
                    controller.showToast(msg)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        GlobalHotKeys.shared.unregisterAll()
    }

    @objc private func checkForUpdatesManually() {
        AppUpdater.shared.checkForUpdates(silent: false) { [weak self] msg in
            self?.mainWindowController?.showToast(msg)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        mainWindowController?.showAndFocusWindow()
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let s = AppSettings.shared
        launchAtLoginMenuItem?.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        hideShortsMenuItem?.state = s.hideShortsEnabled ? .on : .off
        focusModeMenuItem?.state = s.focusModeEnabled ? .on : .off
        hideCommentsMenuItem?.state = s.hideCommentsEnabled ? .on : .off
        hideSidebarMenuItem?.state = s.hideSidebarEnabled ? .on : .off
        cleanUIMenuItem?.state = s.cleanUIEnabled ? .on : .off
        audioOnlyMenuItem?.state = s.audioOnlyEnabled ? .on : .off
        dynamicTintMenuItem?.state = s.dynamicTintEnabled ? .on : .off
        autoPauseMenuItem?.state = s.autoPauseOtherEnabled ? .on : .off
        adSkipMenuItem?.state = s.adSkipEnabled ? .on : .off
        for (t, item) in themeItems {
            item.state = (s.uiTheme == t) ? .on : .off
        }
        for (eq, item) in eqItems {
            item.state = (s.eqPreset == eq) ? .on : .off
        }
        for (b, item) in boostItems {
            item.state = abs(s.volumeBoost - b) < 0.01 ? .on : .off
        }
        for (q, item) in qualityItems {
            item.state = (s.preferredQuality == q) ? .on : .off
        }
        for (rate, item) in speedItems {
            item.state = abs(s.playbackRate - rate) < 0.01 ? .on : .off
        }
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
                mainWindowController?.showToast("Launch at Login: OFF")
            } else {
                try service.register()
                mainWindowController?.showToast("Launch at Login: ON")
            }
        } catch {
            mainWindowController?.showToast("Move TubeStream to /Applications to enable Launch at Login")
        }
    }

    @objc private func selectEQPreset(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let eq = EQPreset(rawValue: raw) {
            mainWindowController?.setEQPreset(eq)
        }
    }

    @objc private func selectVolumeBoost(_ sender: NSMenuItem) {
        if let boost = sender.representedObject as? Double {
            mainWindowController?.setVolumeBoost(boost)
        }
    }

    @objc private func selectTheme(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let t = UITheme(rawValue: raw) {
            mainWindowController?.setUITheme(t)
        }
    }

    @objc private func selectQuality(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let q = VideoQuality(rawValue: raw) {
            mainWindowController?.setPreferredQuality(q)
        }
    }

    @objc private func selectSpeed(_ sender: NSMenuItem) {
        if let rate = sender.representedObject as? Double {
            mainWindowController?.setPlaybackRate(rate)
        }
    }

    @objc private func selectSleepTimer(_ sender: NSMenuItem) {
        if sender.tag == 0 {
            mainWindowController?.cancelSleepTimer()
        } else {
            mainWindowController?.startSleepTimer(minutes: sender.tag)
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // 1. App Menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.delegate = self
        appMenu.addItem(withTitle: "About TubeStream", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        let updItem = appMenu.addItem(withTitle: "Check for Updates...", action: #selector(checkForUpdatesManually), keyEquivalent: "")
        updItem.target = self
        launchAtLoginMenuItem = appMenu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchAtLoginMenuItem?.target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide TubeStream", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit TubeStream", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // 2. Edit Menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let clipItem = editMenu.addItem(withTitle: "Open YouTube Link from Clipboard", action: #selector(MainWindowController.openLinkFromClipboard), keyEquivalent: "V")
        clipItem.keyEquivalentModifierMask = [.command, .shift]
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // 3. View Menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.delegate = self
        viewMenu.addItem(withTitle: "Quick Search...", action: #selector(MainWindowController.openQuickSearch), keyEquivalent: "k")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "YouTube", action: #selector(MainWindowController.selectYouTubeTab), keyEquivalent: "1")
        viewMenu.addItem(withTitle: "YouTube Music", action: #selector(MainWindowController.selectMusicTab), keyEquivalent: "2")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Back", action: #selector(MainWindowController.goBack), keyEquivalent: "[")
        viewMenu.addItem(withTitle: "Forward", action: #selector(MainWindowController.goForward), keyEquivalent: "]")
        viewMenu.addItem(withTitle: "Reload", action: #selector(MainWindowController.reloadPage), keyEquivalent: "r")
        let homeItem = viewMenu.addItem(withTitle: "Home", action: #selector(MainWindowController.goHome), keyEquivalent: "H")
        homeItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(.separator())

        let themeMenu = NSMenu(title: "YouTube UI Theme")
        themeMenu.delegate = self
        for t in UITheme.allCases {
            let item = NSMenuItem(title: t.label, action: #selector(selectTheme(_:)), keyEquivalent: "")
            item.representedObject = t.rawValue
            item.target = self
            themeMenu.addItem(item)
            themeItems[t] = item
        }
        let themeItem = NSMenuItem(title: "YouTube UI Theme", action: nil, keyEquivalent: "")
        themeItem.submenu = themeMenu
        viewMenu.addItem(themeItem)

        let uiMenu = NSMenu(title: "Customize YouTube UI")
        uiMenu.delegate = self
        focusModeMenuItem = uiMenu.addItem(withTitle: "Focus / Zen Mode (Center Player)", action: #selector(MainWindowController.toggleFocusMode), keyEquivalent: "F")
        focusModeMenuItem?.keyEquivalentModifierMask = [.command, .shift]
        audioOnlyMenuItem = uiMenu.addItem(withTitle: "Audio-Only Mode (Battery Saver)", action: #selector(MainWindowController.toggleAudioOnlyMode), keyEquivalent: "")
        dynamicTintMenuItem = uiMenu.addItem(withTitle: "Dynamic Album Art Tint", action: #selector(MainWindowController.toggleDynamicTint), keyEquivalent: "")
        uiMenu.addItem(.separator())
        hideShortsMenuItem = uiMenu.addItem(withTitle: "Hide YouTube Shorts", action: #selector(MainWindowController.toggleHideShorts), keyEquivalent: "")
        hideCommentsMenuItem = uiMenu.addItem(withTitle: "Hide Comments", action: #selector(MainWindowController.toggleHideComments), keyEquivalent: "")
        hideSidebarMenuItem = uiMenu.addItem(withTitle: "Hide Recommended Sidebar", action: #selector(MainWindowController.toggleHideSidebar), keyEquivalent: "")
        cleanUIMenuItem = uiMenu.addItem(withTitle: "Clean Feed (Hide Promos & Banners)", action: #selector(MainWindowController.toggleCleanUI), keyEquivalent: "")
        uiMenu.addItem(.separator())
        uiMenu.addItem(withTitle: "Edit Custom CSS...", action: #selector(MainWindowController.showCustomCSSEditor), keyEquivalent: "")
        let uiItem = NSMenuItem(title: "Customize YouTube UI", action: nil, keyEquivalent: "")
        uiItem.submenu = uiMenu
        viewMenu.addItem(uiItem)

        let compactItem = viewMenu.addItem(withTitle: "Compact Mini-Player Mode", action: #selector(MainWindowController.toggleCompactMode), keyEquivalent: "M")
        compactItem.keyEquivalentModifierMask = [.command, .shift]
        viewMenu.addItem(.separator())

        viewMenu.addItem(withTitle: "Zoom In", action: #selector(MainWindowController.zoomIn), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Zoom Out", action: #selector(MainWindowController.zoomOut), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Actual Size", action: #selector(MainWindowController.zoomReset), keyEquivalent: "0")
        viewMenu.addItem(.separator())
        let fullScreen = viewMenu.addItem(withTitle: "Toggle Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreen.keyEquivalentModifierMask = [.command, .control]
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // 4. Playback Menu
        let playMenuItem = NSMenuItem()
        let playMenu = NSMenu(title: "Playback")
        playMenu.delegate = self

        let playPause = playMenu.addItem(withTitle: "Play / Pause", action: #selector(MainWindowController.togglePlayPause), keyEquivalent: " ")
        playPause.keyEquivalentModifierMask = [.option]
        let nextItem = playMenu.addItem(withTitle: "Next", action: #selector(MainWindowController.nextTrack), keyEquivalent: String(UnicodeScalar(NSRightArrowFunctionKey)!))
        nextItem.keyEquivalentModifierMask = [.command, .option]
        let prevItem = playMenu.addItem(withTitle: "Previous", action: #selector(MainWindowController.previousTrack), keyEquivalent: String(UnicodeScalar(NSLeftArrowFunctionKey)!))
        prevItem.keyEquivalentModifierMask = [.command, .option]
        playMenu.addItem(.separator())

        playMenu.addItem(withTitle: "Download Current Video / Audio...", action: #selector(MainWindowController.downloadCurrentMedia), keyEquivalent: "d")
        let dlMgrItem = playMenu.addItem(withTitle: "Downloads Manager", action: #selector(MainWindowController.showDownloadsManager), keyEquivalent: "l")
        dlMgrItem.keyEquivalentModifierMask = [.command, .option]
        let snapItem = playMenu.addItem(withTitle: "Save Clean Video Snapshot (PNG)", action: #selector(MainWindowController.captureVideoSnapshot), keyEquivalent: "S")
        snapItem.keyEquivalentModifierMask = [.command, .shift]
        playMenu.addItem(.separator())

        playMenu.addItem(withTitle: "Add Timestamped Bookmark...", action: #selector(MainWindowController.addCurrentBookmark), keyEquivalent: "b")
        let showBmItem = playMenu.addItem(withTitle: "Bookmarks Manager", action: #selector(MainWindowController.showBookmarksWindow), keyEquivalent: "B")
        showBmItem.keyEquivalentModifierMask = [.command, .shift]
        playMenu.addItem(.separator())

        let eqMenu = NSMenu(title: "Audio Equalizer")
        eqMenu.delegate = self
        for eq in EQPreset.allCases {
            let item = NSMenuItem(title: eq.label, action: #selector(selectEQPreset(_:)), keyEquivalent: "")
            item.representedObject = eq.rawValue
            item.target = self
            eqMenu.addItem(item)
            eqItems[eq] = item
        }
        let eqItem = NSMenuItem(title: "Audio Equalizer", action: nil, keyEquivalent: "")
        eqItem.submenu = eqMenu
        playMenu.addItem(eqItem)

        let boostMenu = NSMenu(title: "Volume Booster")
        boostMenu.delegate = self
        for b in [1.0, 1.5, 2.0, 2.5, 3.0] {
            let item = NSMenuItem(title: "\(Int(b * 100))%\(b == 1.0 ? " (Normal)" : "")", action: #selector(selectVolumeBoost(_:)), keyEquivalent: "")
            item.representedObject = b
            item.target = self
            boostMenu.addItem(item)
            boostItems[b] = item
        }
        let boostItem = NSMenuItem(title: "Volume Booster", action: nil, keyEquivalent: "")
        boostItem.submenu = boostMenu
        playMenu.addItem(boostItem)

        let loopMenu = NSMenu(title: "A–B Section Loop")
        let loopA = loopMenu.addItem(withTitle: "Set Loop Start (A)", action: #selector(MainWindowController.setLoopPointA), keyEquivalent: "1")
        loopA.keyEquivalentModifierMask = [.command, .option]
        let loopB = loopMenu.addItem(withTitle: "Set Loop End (B)", action: #selector(MainWindowController.setLoopPointB), keyEquivalent: "2")
        loopB.keyEquivalentModifierMask = [.command, .option]
        let loopClear = loopMenu.addItem(withTitle: "Clear A–B Loop", action: #selector(MainWindowController.clearABLoop), keyEquivalent: "0")
        loopClear.keyEquivalentModifierMask = [.command, .option]
        let loopItem = NSMenuItem(title: "A–B Section Loop", action: nil, keyEquivalent: "")
        loopItem.submenu = loopMenu
        playMenu.addItem(loopItem)
        playMenu.addItem(.separator())

        let speedMenu = NSMenu(title: "Playback Speed")
        speedMenu.delegate = self
        for rate in [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0] {
            let item = NSMenuItem(title: String(format: "%.2gx", rate), action: #selector(selectSpeed(_:)), keyEquivalent: "")
            item.representedObject = rate
            item.target = self
            speedMenu.addItem(item)
            speedItems[rate] = item
        }
        speedMenu.addItem(.separator())
        let faster = speedMenu.addItem(withTitle: "Faster (+0.25x)", action: #selector(MainWindowController.increaseSpeed), keyEquivalent: "]")
        faster.keyEquivalentModifierMask = [.command, .option]
        let slower = speedMenu.addItem(withTitle: "Slower (-0.25x)", action: #selector(MainWindowController.decreaseSpeed), keyEquivalent: "[")
        slower.keyEquivalentModifierMask = [.command, .option]
        let resetSpd = speedMenu.addItem(withTitle: "Normal (1x)", action: #selector(MainWindowController.resetSpeed), keyEquivalent: "\\")
        resetSpd.keyEquivalentModifierMask = [.command, .option]
        let speedItem = NSMenuItem(title: "Playback Speed", action: nil, keyEquivalent: "")
        speedItem.submenu = speedMenu
        playMenu.addItem(speedItem)

        let qualityMenu = NSMenu(title: "Default Quality")
        qualityMenu.delegate = self
        for q in VideoQuality.allCases {
            let item = NSMenuItem(title: q.label, action: #selector(selectQuality(_:)), keyEquivalent: "")
            item.representedObject = q.rawValue
            item.target = self
            qualityMenu.addItem(item)
            qualityItems[q] = item
        }
        let qualityItem = NSMenuItem(title: "Default Video Quality", action: nil, keyEquivalent: "")
        qualityItem.submenu = qualityMenu
        playMenu.addItem(qualityItem)

        let sleepMenu = NSMenu(title: "Sleep Timer")
        for mins in [15, 30, 45, 60] {
            let item = NSMenuItem(title: "\(mins) minutes", action: #selector(selectSleepTimer(_:)), keyEquivalent: "")
            item.tag = mins
            item.target = self
            sleepMenu.addItem(item)
        }
        sleepMenu.addItem(.separator())
        let cancelSleep = NSMenuItem(title: "Cancel Sleep Timer", action: #selector(selectSleepTimer(_:)), keyEquivalent: "")
        cancelSleep.tag = 0
        cancelSleep.target = self
        sleepMenu.addItem(cancelSleep)
        let sleepItem = NSMenuItem(title: "Sleep Timer", action: nil, keyEquivalent: "")
        sleepItem.submenu = sleepMenu
        playMenu.addItem(sleepItem)

        playMenu.addItem(.separator())
        let pipItem = playMenu.addItem(withTitle: "Picture in Picture", action: #selector(MainWindowController.togglePiP), keyEquivalent: "P")
        pipItem.keyEquivalentModifierMask = [.command, .shift]
        adSkipMenuItem = playMenu.addItem(withTitle: "Auto-Skip Ads", action: #selector(MainWindowController.toggleAdSkip), keyEquivalent: "A")
        adSkipMenuItem?.keyEquivalentModifierMask = [.command, .shift]
        autoPauseMenuItem = playMenu.addItem(withTitle: "Smart Auto-Pause Other Tab", action: #selector(MainWindowController.toggleAutoPauseOther), keyEquivalent: "")

        playMenuItem.submenu = playMenu
        mainMenu.addItem(playMenuItem)

        // 5. Window Menu
        let winMenuItem = NSMenuItem()
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        let pinItem = winMenu.addItem(withTitle: "Always on Top", action: #selector(MainWindowController.toggleAlwaysOnTop), keyEquivalent: "T")
        pinItem.keyEquivalentModifierMask = [.command, .shift]
        winMenu.addItem(.separator())
        winMenu.addItem(withTitle: "Hide to Background", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenuItem.submenu = winMenu
        mainMenu.addItem(winMenuItem)

        NSApp.mainMenu = mainMenu
    }
}

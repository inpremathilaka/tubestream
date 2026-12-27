import Cocoa
import WebKit
import TubeStreamCore
import TubeStreamWebScript

final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?
    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

@MainActor
final class MainWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {

    private var youtubeWebView: WKWebView!
    private var musicWebView: WKWebView?
    private(set) var currentTab: ServiceTab = .youtube
    private var lastPlayingTab: ServiceTab = .youtube
    private var containerView: NSView!

    private var tabSegmentedControl: NSSegmentedControl!
    private var backButton: NSButton!
    private var forwardButton: NSButton!
    private var reloadButton: NSButton!
    private var downloadButton: NSButton!
    private var focusButton: NSButton!
    private var pipButton: NSButton!
    private var compactButton: NSButton!
    private var pinButton: NSButton!
    private var adSkipButton: NSButton!

    private var popupControllers: [PopupWindowController] = []
    private var bookmarksController: BookmarksWindowController?
    private var customCSSController: CustomCSSWindowController?
    private var quickSearchController: QuickSearchPanelController?
    private var isAlwaysOnTop = false
    private var isCompactMode = false
    private var savedRegularFrame: NSRect?

    private var sleepTimer: Timer?
    private var sleepEndDate: Date?
    var onStatusUpdate: ((NowPlayingState?, String?) -> Void)?
    private var lastNowPlaying: NowPlayingState?
    private var pendingSnapshotRequest = false

    private var activeWebView: WKWebView {
        if currentTab == .youtubeMusic, let mv = musicWebView {
            return mv
        }
        return youtubeWebView
    }

    private var playbackTargetWebView: WKWebView {
        if lastPlayingTab == .youtubeMusic, let mv = musicWebView {
            return mv
        }
        return activeWebView
    }

    init() {
        let initialRect = NSRect(x: 0, y: 0, width: 1280, height: 820)
        let window = NSWindow(
            contentRect: initialRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 360, height: 320)
        window.title = "TubeStream"
        window.titleVisibility = .hidden
        window.toolbarStyle = .unifiedCompact
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedRed: 0.06, green: 0.06, blue: 0.06, alpha: 1.0)
        window.isReleasedWhenClosed = false
        window.center()
        window.setFrameAutosaveName("TubeStreamMainWindow")

        super.init(window: window)
        window.delegate = self

        setupContainer()
        setupWebViews()
        setupToolbar()
        setupMediaAndHotKeys()
        applyWindowThemeColor()

        switchToTab(AppSettings.shared.lastTab)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    func toggleWindowVisibility() {
        guard let win = window else { return }
        if win.isVisible && NSApp.isActive {
            win.orderOut(nil)
        } else {
            showAndFocusWindow()
        }
    }

    func showAndFocusWindow() {
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func setupContainer() {
        guard let window = window else { return }
        containerView = NSView(frame: window.contentLayoutRect)
        containerView.autoresizingMask = [.width, .height]
        window.contentView = containerView
    }

    private func makeWebViewConfiguration(for tab: ServiceTab) -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.preferences.isElementFullscreenEnabled = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true

        let script = WKUserScript(
            source: TubeStreamWebScript.makeUserScript(tabRawValue: tab.rawValue),
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(script)
        config.userContentController.add(WeakScriptMessageHandler(self), name: "tubeStream")
        return config
    }

    private func createWebView(for tab: ServiceTab) -> WKWebView {
        let webView = WKWebView(frame: containerView.bounds, configuration: makeWebViewConfiguration(for: tab))
        webView.autoresizingMask = [.width, .height]
        webView.customUserAgent = kSafariUserAgent
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.wantsLayer = true
        webView.layer?.backgroundColor = NSColor(srgbRed: 0.06, green: 0.06, blue: 0.06, alpha: 1.0).cgColor
        webView.load(URLRequest(url: tab.homeURL))
        return webView
    }

    private func setupWebViews() {
        youtubeWebView = createWebView(for: .youtube)
        containerView.addSubview(youtubeWebView)
    }

    private func ensureMusicWebView() -> WKWebView {
        if let existing = musicWebView { return existing }
        let mv = createWebView(for: .youtubeMusic)
        mv.isHidden = true
        containerView.addSubview(mv)
        musicWebView = mv
        return mv
    }

    private func setupMediaAndHotKeys() {
        let media = MediaBridge.shared
        media.onPlayPause = { [weak self] in self?.togglePlayPause() }
        media.onPlay = { [weak self] in self?.sendPlay(true) }
        media.onPause = { [weak self] in self?.sendPlay(false) }
        media.onNext = { [weak self] in self?.nextTrack() }
        media.onPrevious = { [weak self] in self?.previousTrack() }
        media.onArtworkColorExtracted = { [weak self] color in
            guard let self = self, AppSettings.shared.dynamicTintEnabled else { return }
            self.window?.backgroundColor = color
        }

        let hk = GlobalHotKeys.shared
        hk.onTogglePlayPause = { [weak self] in self?.togglePlayPause() }
        hk.onNextTrack = { [weak self] in self?.nextTrack() }
        hk.onPreviousTrack = { [weak self] in self?.previousTrack() }
        hk.onToggleWindow = { [weak self] in self?.toggleWindowVisibility() }
        hk.registerAll()
    }

    private enum ToolbarID {
        static let navGroup = NSToolbarItem.Identifier("navGroup")
        static let serviceTabs = NSToolbarItem.Identifier("serviceTabs")
        static let actionsGroup = NSToolbarItem.Identifier("actionsGroup")
    }

    private func setupToolbar() {
        let toolbar = NSToolbar(identifier: "TubeStreamToolbarV21")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        window?.toolbar = toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [ToolbarID.navGroup, .flexibleSpace, ToolbarID.serviceTabs, .flexibleSpace, ToolbarID.actionsGroup]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch itemIdentifier {
        case ToolbarID.navGroup:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let stack = NSStackView()
            stack.orientation = .horizontal
            stack.spacing = 4

            backButton = makeToolbarButton(symbol: "chevron.left", tooltip: "Back (⌘[)", action: #selector(goBack))
            forwardButton = makeToolbarButton(symbol: "chevron.right", tooltip: "Forward (⌘])", action: #selector(goForward))
            reloadButton = makeToolbarButton(symbol: "arrow.clockwise", tooltip: "Reload (⌘R)", action: #selector(reloadPage))
            let homeBtn = makeToolbarButton(symbol: "house", tooltip: "Home (⇧⌘H)", action: #selector(goHome))

            stack.addArrangedSubview(backButton)
            stack.addArrangedSubview(forwardButton)
            stack.addArrangedSubview(reloadButton)
            stack.addArrangedSubview(homeBtn)
            item.view = stack
            return item

        case ToolbarID.serviceTabs:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let control = NSSegmentedControl(
                labels: ["YouTube", "Music"],
                trackingMode: .selectOne,
                target: self,
                action: #selector(tabSegmentChanged(_:))
            )
            control.segmentStyle = .rounded
            control.selectedSegment = currentTab.rawValue
            control.setWidth(96, forSegment: 0)
            control.setWidth(92, forSegment: 1)
            if let ytImg = NSImage(systemSymbolName: "play.rectangle.fill", accessibilityDescription: "YouTube") {
                control.setImage(ytImg, forSegment: 0)
            }
            if let musicImg = NSImage(systemSymbolName: "music.note", accessibilityDescription: "YouTube Music") {
                control.setImage(musicImg, forSegment: 1)
            }
            tabSegmentedControl = control
            item.view = control
            return item

        case ToolbarID.actionsGroup:
            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            let stack = NSStackView()
            stack.orientation = .horizontal
            stack.spacing = 4

            let searchBtn = makeToolbarButton(symbol: "magnifyingglass", tooltip: "Quick Search (⌘K)", action: #selector(openQuickSearch))
            downloadButton = makeToolbarButton(symbol: "arrow.down.circle", tooltip: "Download Video / Audio (⌘D)", action: #selector(downloadCurrentMedia))
            let dlListBtn = makeToolbarButton(symbol: "tray.and.arrow.down", tooltip: "Downloads Manager (⌥⌘L)", action: #selector(showDownloadsManager))
            let clipBtn = makeToolbarButton(symbol: "doc.on.clipboard", tooltip: "Open Link from Clipboard (⇧⌘V)", action: #selector(openLinkFromClipboard))
            focusButton = makeToolbarButton(symbol: "eye.slash", tooltip: "Focus / Zen Mode (⇧⌘F)", action: #selector(toggleFocusMode))
            pipButton = makeToolbarButton(symbol: "pip.enter", tooltip: "Picture in Picture (⇧⌘P)", action: #selector(togglePiP))
            compactButton = makeToolbarButton(symbol: "rectangle.compress.vertical", tooltip: "Compact Mini-Player (⇧⌘M)", action: #selector(toggleCompactMode))
            pinButton = makeToolbarButton(symbol: "pin", tooltip: "Always on Top (⇧⌘T)", action: #selector(toggleAlwaysOnTop))
            adSkipButton = makeToolbarButton(symbol: "shield.checkered", tooltip: "Auto-Skip Ads (⇧⌘A)", action: #selector(toggleAdSkip))

            updateFocusButtonAppearance()
            updateAdSkipButtonAppearance()

            stack.addArrangedSubview(searchBtn)
            stack.addArrangedSubview(downloadButton)
            stack.addArrangedSubview(dlListBtn)
            stack.addArrangedSubview(clipBtn)
            stack.addArrangedSubview(focusButton)
            stack.addArrangedSubview(pipButton)
            stack.addArrangedSubview(compactButton)
            stack.addArrangedSubview(pinButton)
            stack.addArrangedSubview(adSkipButton)
            item.view = stack
            return item

        default:
            return nil
        }
    }

    private func makeToolbarButton(symbol: String, tooltip: String, action: Selector) -> NSButton {
        let btn = NSButton()
        btn.bezelStyle = .texturedRounded
        btn.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)
        btn.toolTip = tooltip
        btn.target = self
        btn.action = action
        btn.setButtonType(.momentaryPushIn)
        return btn
    }

    func syncConfigToAllWebViews() {
        syncConfig(to: youtubeWebView)
        if let mv = musicWebView { syncConfig(to: mv) }
    }

    private func syncConfig(to webView: WKWebView) {
        let s = AppSettings.shared
        let cssData = try? JSONSerialization.data(withJSONObject: [s.customCSS], options: [])
        let cssArrayStr = cssData.flatMap { String(data: $0, encoding: .utf8) } ?? "[\"\"]"
        let js = """
        window.__tubeStreamApplyConfig && window.__tubeStreamApplyConfig({
            adSkip: \(s.adSkipEnabled ? "true" : "false"),
            hideShorts: \(s.hideShortsEnabled ? "true" : "false"),
            quality: '\(s.preferredQuality.rawValue)',
            playbackRate: \(s.playbackRate),
            uiTheme: '\(s.uiTheme.rawValue)',
            focusMode: \(s.focusModeEnabled ? "true" : "false"),
            hideComments: \(s.hideCommentsEnabled ? "true" : "false"),
            hideSidebar: \(s.hideSidebarEnabled ? "true" : "false"),
            cleanUI: \(s.cleanUIEnabled ? "true" : "false"),
            eqPreset: '\(s.eqPreset.rawValue)',
            volumeBoost: \(s.volumeBoost),
            audioOnly: \(s.audioOnlyEnabled ? "true" : "false"),
            customCSS: (\(cssArrayStr))[0]
        });
        """
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func applyWindowThemeColor() {
        switch AppSettings.shared.uiTheme {
        case .defaultDark:
            window?.backgroundColor = NSColor(srgbRed: 0.06, green: 0.06, blue: 0.06, alpha: 1.0)
        case .oledBlack:
            window?.backgroundColor = NSColor.black
        case .midnightGlass:
            window?.backgroundColor = NSColor(srgbRed: 0.043, green: 0.063, blue: 0.125, alpha: 1.0)
        case .cinemaCrimson:
            window?.backgroundColor = NSColor(srgbRed: 0.067, green: 0.035, blue: 0.047, alpha: 1.0)
        }
    }

    func setUITheme(_ theme: UITheme) {
        AppSettings.shared.uiTheme = theme
        applyWindowThemeColor()
        syncConfigToAllWebViews()
        showToast("Theme: \(theme.label)")
    }

    @objc func toggleFocusMode() {
        AppSettings.shared.focusModeEnabled.toggle()
        updateFocusButtonAppearance()
        syncConfigToAllWebViews()
        showToast("Focus Mode: \(AppSettings.shared.focusModeEnabled ? "ON" : "OFF")")
    }

    @objc func toggleHideComments() {
        AppSettings.shared.hideCommentsEnabled.toggle()
        syncConfigToAllWebViews()
        showToast("Hide Comments: \(AppSettings.shared.hideCommentsEnabled ? "ON" : "OFF")")
    }

    @objc func toggleHideSidebar() {
        AppSettings.shared.hideSidebarEnabled.toggle()
        syncConfigToAllWebViews()
        showToast("Hide Sidebar: \(AppSettings.shared.hideSidebarEnabled ? "ON" : "OFF")")
    }

    @objc func toggleCleanUI() {
        AppSettings.shared.cleanUIEnabled.toggle()
        syncConfigToAllWebViews()
        showToast("Clean Feed UI: \(AppSettings.shared.cleanUIEnabled ? "ON" : "OFF")")
    }

    @objc func toggleAudioOnlyMode() {
        AppSettings.shared.audioOnlyEnabled.toggle()
        syncConfigToAllWebViews()
        showToast("Audio-Only Mode: \(AppSettings.shared.audioOnlyEnabled ? "ON" : "OFF")")
    }

    @objc func toggleDynamicTint() {
        AppSettings.shared.dynamicTintEnabled.toggle()
        if !AppSettings.shared.dynamicTintEnabled {
            applyWindowThemeColor()
        }
        showToast("Dynamic Album Art Tint: \(AppSettings.shared.dynamicTintEnabled ? "ON" : "OFF")")
    }

    func setEQPreset(_ preset: EQPreset) {
        AppSettings.shared.eqPreset = preset
        syncConfigToAllWebViews()
        showToast("Audio EQ: \(preset.label)")
    }

    func setVolumeBoost(_ boost: Double) {
        AppSettings.shared.volumeBoost = boost
        syncConfigToAllWebViews()
        showToast("Volume Boost: \(Int(boost * 100))%")
    }

    @objc func setLoopPointA() {
        activeWebView.evaluateJavaScript("window.__tsSetLoopA && window.__tsSetLoopA();", completionHandler: nil)
    }

    @objc func setLoopPointB() {
        activeWebView.evaluateJavaScript("window.__tsSetLoopB && window.__tsSetLoopB();", completionHandler: nil)
    }

    @objc func clearABLoop() {
        activeWebView.evaluateJavaScript("window.__tsClearLoop && window.__tsClearLoop();", completionHandler: nil)
    }

    @objc func captureVideoSnapshot() {
        pendingSnapshotRequest = true
        activeWebView.evaluateJavaScript("window.__tsCaptureSnapshot && window.__tsCaptureSnapshot();", completionHandler: nil)
    }

    @objc func openQuickSearch() {
        if quickSearchController == nil {
            let qc = QuickSearchPanelController()
            qc.onSubmit = { [weak self] query, tab in
                self?.handleQuickSearch(query: query, tab: tab)
            }
            quickSearchController = qc
        }
        quickSearchController?.open(defaultTab: currentTab, relativeTo: window)
    }

    private func handleQuickSearch(query: String, tab: ServiceTab) {
        if let url = URL(string: query), URLValidator.isYouTubeURL(url) {
            let targetTab: ServiceTab = URLValidator.isYouTubeMusicURL(url) ? .youtubeMusic : .youtube
            switchToTab(targetTab)
            activeWebView.load(URLRequest(url: url))
            showAndFocusWindow()
            return
        }
        switchToTab(tab)
        var comps = URLComponents(url: tab.homeURL, resolvingAgainstBaseURL: false)
        if tab == .youtube {
            comps?.path = "/results"
            comps?.queryItems = [URLQueryItem(name: "search_query", value: query)]
        } else {
            comps?.path = "/search"
            comps?.queryItems = [URLQueryItem(name: "q", value: query)]
        }
        if let targetURL = comps?.url {
            activeWebView.load(URLRequest(url: targetURL))
            showAndFocusWindow()
        }
    }

    @objc func addCurrentBookmark() {
        guard let url = activeWebView.url, URLValidator.isYouTubeURL(url) else {
            showToast("Open a YouTube video first to bookmark")
            return
        }
        let pageTitle = (activeWebView.title ?? url.absoluteString)
            .replacingOccurrences(of: " - YouTube Music", with: "")
            .replacingOccurrences(of: " - YouTube", with: "")
        activeWebView.evaluateJavaScript("(function(){ const v=document.querySelector('video'); return v ? Math.floor(v.currentTime || 0) : 0; })();") { [weak self] res, _ in
            guard let self = self else { return }
            let secs = (res as? Int) ?? Int((res as? Double) ?? 0)
            let alert = NSAlert()
            alert.messageText = "Add Timestamped Bookmark"
            alert.informativeText = "\(pageTitle)  @  \(String(format: "%02d:%02d", secs / 60, secs % 60))"
            let noteField = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24))
            noteField.placeholderString = "Optional note (e.g. Guitar solo, Key formula)..."
            alert.accessoryView = noteField
            alert.addButton(withTitle: "Save Bookmark")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                BookmarkStore.shared.add(
                    title: pageTitle,
                    urlString: url.absoluteString,
                    seconds: secs,
                    note: noteField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines),
                    tab: self.currentTab
                )
                self.showToast("Bookmark saved!")
            }
        }
    }

    @objc func showBookmarksWindow() {
        if bookmarksController == nil {
            let bc = BookmarksWindowController()
            bc.onOpenBookmark = { [weak self] bm in
                guard let self = self, let targetURL = bm.jumpURL else { return }
                let tab = ServiceTab(rawValue: bm.tabRawValue) ?? .youtube
                self.switchToTab(tab)
                self.activeWebView.load(URLRequest(url: targetURL))
                self.showAndFocusWindow()
                self.showToast("Jumped to \(bm.formattedTime)")
            }
            bookmarksController = bc
        }
        bookmarksController?.reload()
        bookmarksController?.showWindow(nil)
        bookmarksController?.window?.makeKeyAndOrderFront(nil)
    }

    @objc func showCustomCSSEditor() {
        if customCSSController == nil {
            let cc = CustomCSSWindowController()
            cc.onSaveCSS = { [weak self] css in
                AppSettings.shared.customCSS = css
                self?.syncConfigToAllWebViews()
                self?.showToast(css.isEmpty ? "Custom CSS cleared" : "Custom CSS applied!")
            }
            customCSSController = cc
        }
        customCSSController?.refreshText()
        customCSSController?.showWindow(nil)
        customCSSController?.window?.makeKeyAndOrderFront(nil)
    }

    private func saveSnapshotDataURL(_ dataURL: String) {
        guard pendingSnapshotRequest else { return }
        pendingSnapshotRequest = false
        let prefix = "data:image/png;base64,"
        guard dataURL.hasPrefix(prefix),
              dataURL.utf8.count <= 25_000_000,
              let commaIdx = dataURL.firstIndex(of: ",") else { return }
        let base64Str = String(dataURL[dataURL.index(after: commaIdx)...])
        guard let data = Data(base64Encoded: base64Str),
              data.count <= 20_000_000,
              data.prefix(8) == Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) else { return }
        let dir = MediaDownloader.shared.downloadsDirectory.appendingPathComponent("Snapshots", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        let fileURL = dir.appendingPathComponent("TubeStream_\(formatter.string(from: Date())).png")
        do {
            try data.write(to: fileURL)
            showToast("Snapshot saved: Downloads/TubeStream/Snapshots/")
        } catch {
            showToast("Failed to save snapshot")
        }
    }

    private func updateFocusButtonAppearance() {
        let on = AppSettings.shared.focusModeEnabled
        focusButton?.image = NSImage(systemSymbolName: on ? "eye.slash.fill" : "eye.slash", accessibilityDescription: "Focus Mode")
        focusButton?.contentTintColor = on ? .systemPurple : nil
    }

    func showToast(_ message: String) {
        guard let data = try? JSONSerialization.data(withJSONObject: [message], options: []),
              let jsonArr = String(data: data, encoding: .utf8) else { return }
        activeWebView.evaluateJavaScript("window.__tubeStreamToast && window.__tubeStreamToast((\(jsonArr))[0]);", completionHandler: nil)
    }

    @objc func downloadCurrentMedia() {
        guard let url = activeWebView.url, URLValidator.isYouTubeURL(url) else {
            showToast("Open a YouTube video or song to download")
            return
        }
        let pageTitle = activeWebView.title?
            .replacingOccurrences(of: " - YouTube Music", with: "")
            .replacingOccurrences(of: " - YouTube", with: "")
        MediaDownloader.shared.promptAndDownload(url: url, suggestedTitle: pageTitle, parentWindow: window) { [weak self] msg in
            self?.showToast(msg)
        }
    }

    @objc func showDownloadsManager() {
        MediaDownloader.shared.showDownloadsWindow()
    }

    @objc func tabSegmentChanged(_ sender: NSSegmentedControl) {
        if let tab = ServiceTab(rawValue: sender.selectedSegment) {
            switchToTab(tab)
        }
    }

    @objc func selectYouTubeTab() { switchToTab(.youtube) }
    @objc func selectMusicTab() { switchToTab(.youtubeMusic) }

    func switchToTab(_ tab: ServiceTab) {
        currentTab = tab
        AppSettings.shared.lastTab = tab
        tabSegmentedControl?.selectedSegment = tab.rawValue

        if tab == .youtube {
            youtubeWebView.isHidden = false
            musicWebView?.isHidden = true
        } else {
            let mv = ensureMusicWebView()
            youtubeWebView.isHidden = true
            mv.isHidden = false
        }

        syncConfig(to: activeWebView)
        updateNavigationButtons()
        window?.title = "\(tab.title) — TubeStream"
    }

    @objc func goBack() { if activeWebView.canGoBack { activeWebView.goBack() } }
    @objc func goForward() { if activeWebView.canGoForward { activeWebView.goForward() } }
    @objc func reloadPage() { activeWebView.reload() }
    @objc func goHome() { activeWebView.load(URLRequest(url: currentTab.homeURL)) }

    @objc func openLinkFromClipboard() {
        guard let raw = NSPasteboard.general.string(forType: .string) else {
            showToast("Clipboard is empty")
            return
        }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let matches = detector?.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)) ?? []
        let ytURL = matches.compactMap { $0.url }.first { URLValidator.isYouTubeURL($0) }

        guard let targetURL = ytURL else {
            showToast("No valid YouTube link found in clipboard")
            return
        }

        let isMusic = URLValidator.isYouTubeMusicURL(targetURL)
        switchToTab(isMusic ? .youtubeMusic : .youtube)
        activeWebView.load(URLRequest(url: targetURL))
        showAndFocusWindow()
        showToast("Opening \(isMusic ? "YouTube Music" : "YouTube") link...")
    }

    @objc func toggleCompactMode() {
        guard let win = window else { return }
        if !isCompactMode {
            savedRegularFrame = win.frame
            let screenFrame = win.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let compactSize = NSSize(width: 400, height: 520)
            let origin = NSPoint(x: screenFrame.maxX - compactSize.width - 24, y: screenFrame.minY + 24)
            win.setFrame(NSRect(origin: origin, size: compactSize), display: true, animate: true)
            isCompactMode = true
            compactButton?.image = NSImage(systemSymbolName: "rectangle.expand.vertical", accessibilityDescription: "Expand Window")
            compactButton?.contentTintColor = .systemBlue
            showToast("Compact Mini-Player ON")
        } else {
            if let prev = savedRegularFrame {
                win.setFrame(prev, display: true, animate: true)
            } else {
                win.setFrame(NSRect(x: 100, y: 100, width: 1280, height: 820), display: true, animate: true)
            }
            isCompactMode = false
            compactButton?.image = NSImage(systemSymbolName: "rectangle.compress.vertical", accessibilityDescription: "Compact Mini-Player")
            compactButton?.contentTintColor = nil
            showToast("Full Window Restored")
        }
    }

    @objc func togglePiP() {
        let js = """
        (function() {
            const v = document.querySelector('video');
            if (!v) return;
            if (document.pictureInPictureElement) {
                document.exitPictureInPicture();
            } else if (v.requestPictureInPicture) {
                v.requestPictureInPicture().catch(() => {});
            } else if (v.webkitSetPresentationMode) {
                v.webkitSetPresentationMode(v.webkitPresentationMode === 'picture-in-picture' ? 'inline' : 'picture-in-picture');
            }
        })();
        """
        activeWebView.evaluateJavaScript(js, completionHandler: nil)
    }

    @objc func toggleAlwaysOnTop() {
        isAlwaysOnTop.toggle()
        window?.level = isAlwaysOnTop ? .floating : .normal
        pinButton?.image = NSImage(systemSymbolName: isAlwaysOnTop ? "pin.fill" : "pin", accessibilityDescription: "Always on Top")
        pinButton?.contentTintColor = isAlwaysOnTop ? .systemRed : nil
        showToast("Always on Top: \(isAlwaysOnTop ? "ON" : "OFF")")
    }

    @objc func toggleAdSkip() {
        AppSettings.shared.adSkipEnabled.toggle()
        updateAdSkipButtonAppearance()
        syncConfigToAllWebViews()
        showToast("Auto-Skip Ads: \(AppSettings.shared.adSkipEnabled ? "ON" : "OFF")")
    }

    @objc func toggleHideShorts() {
        AppSettings.shared.hideShortsEnabled.toggle()
        syncConfigToAllWebViews()
        showToast("Hide Shorts: \(AppSettings.shared.hideShortsEnabled ? "ON" : "OFF")")
    }

    @objc func toggleAutoPauseOther() {
        AppSettings.shared.autoPauseOtherEnabled.toggle()
        showToast("Smart Auto-Pause: \(AppSettings.shared.autoPauseOtherEnabled ? "ON" : "OFF")")
    }

    private func updateAdSkipButtonAppearance() {
        let on = AppSettings.shared.adSkipEnabled
        adSkipButton?.image = NSImage(systemSymbolName: on ? "shield.checkered" : "shield.slash", accessibilityDescription: "Auto-Skip Ads")
        adSkipButton?.toolTip = "Auto-Skip Ads: \(on ? "ON" : "OFF") (⇧⌘A)"
        adSkipButton?.contentTintColor = on ? .systemGreen : .secondaryLabelColor
    }

    func setPreferredQuality(_ quality: VideoQuality) {
        AppSettings.shared.preferredQuality = quality
        syncConfigToAllWebViews()
        showToast("Default Quality: \(quality.label)")
    }

    func setPlaybackRate(_ rate: Double) {
        let clamped = max(0.5, min(3.0, (rate * 4).rounded() / 4))
        AppSettings.shared.playbackRate = clamped
        syncConfigToAllWebViews()
        showToast(String(format: "Speed: %.2gx", clamped))
    }

    @objc func increaseSpeed() { setPlaybackRate(AppSettings.shared.playbackRate + 0.25) }
    @objc func decreaseSpeed() { setPlaybackRate(AppSettings.shared.playbackRate - 0.25) }
    @objc func resetSpeed() { setPlaybackRate(1.0) }

    func startSleepTimer(minutes: Int) {
        cancelSleepTimer(silent: true)
        sleepEndDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        sleepTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkSleepTimer() }
        }
        showToast("Sleep Timer set: \(minutes) min")
        notifyStatusObservers()
    }

    func cancelSleepTimer(silent: Bool = false) {
        sleepTimer?.invalidate()
        sleepTimer = nil
        sleepEndDate = nil
        if !silent { showToast("Sleep Timer cancelled") }
        notifyStatusObservers()
    }

    var sleepTimerRemainingText: String? {
        guard let end = sleepEndDate else { return nil }
        let rem = Int(ceil(end.timeIntervalSinceNow / 60.0))
        return rem > 0 ? "\(rem)m left" : nil
    }

    private func checkSleepTimer() {
        guard let end = sleepEndDate else { return }
        if Date() >= end {
            cancelSleepTimer(silent: true)
            pauseAllTabs()
            showToast("Sleep Timer ended — Playback paused")
        }
        notifyStatusObservers()
    }

    private func pauseAllTabs() {
        youtubeWebView.evaluateJavaScript("window.__tubeStreamForcePause && window.__tubeStreamForcePause();", completionHandler: nil)
        musicWebView?.evaluateJavaScript("window.__tubeStreamForcePause && window.__tubeStreamForcePause();", completionHandler: nil)
    }

    @objc func togglePlayPause() {
        let js = """
        (function() {
            const btn = document.querySelector('.ytp-play-button, #play-pause-button');
            if (btn) { btn.click(); return; }
            const v = document.querySelector('video');
            if (v) { v.paused ? v.play() : v.pause(); }
        })();
        """
        playbackTargetWebView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func sendPlay(_ shouldPlay: Bool) {
        let js = """
        (function() {
            const v = document.querySelector('video');
            if (v) { \(shouldPlay ? "v.play()" : "v.pause()"); }
        })();
        """
        playbackTargetWebView.evaluateJavaScript(js, completionHandler: nil)
    }

    @objc func nextTrack() {
        let js = "const b = document.querySelector('.ytp-next-button, .next-button'); if (b) b.click();"
        playbackTargetWebView.evaluateJavaScript(js, completionHandler: nil)
    }

    @objc func previousTrack() {
        let js = "const b = document.querySelector('.ytp-prev-button, .previous-button'); if (b) b.click();"
        playbackTargetWebView.evaluateJavaScript(js, completionHandler: nil)
    }

    @objc func zoomIn() { activeWebView.pageZoom = min(activeWebView.pageZoom + 0.1, 2.0) }
    @objc func zoomOut() { activeWebView.pageZoom = max(activeWebView.pageZoom - 0.1, 0.5) }
    @objc func zoomReset() { activeWebView.pageZoom = 1.0 }

    private func updateNavigationButtons() {
        backButton?.isEnabled = activeWebView.canGoBack
        forwardButton?.isEnabled = activeWebView.canGoForward
    }

    private func notifyStatusObservers() {
        onStatusUpdate?(lastNowPlaying, sleepTimerRemainingText)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "tubeStream",
              message.frameInfo.isMainFrame,
              URLValidator.isYouTubeOriginHost(message.frameInfo.securityOrigin.host),
              let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        if type == "snapshot", let dataURL = body["dataURL"] as? String {
            saveSnapshotDataURL(dataURL)
            return
        }

        guard type == "mediaState",
              let tabRaw = body["tab"] as? Int,
              let tab = ServiceTab(rawValue: tabRaw) else { return }

        let isPlaying = body["isPlaying"] as? Bool ?? false
        let stateChanged = body["stateChanged"] as? Bool ?? false
        let title = body["title"] as? String ?? ""
        let artist = body["artist"] as? String ?? ""
        let artwork = body["artwork"] as? String ?? ""
        let duration = body["duration"] as? Double ?? 0
        let currentTime = body["currentTime"] as? Double ?? 0
        let rate = body["playbackRate"] as? Double ?? 1.0

        if isPlaying && stateChanged && AppSettings.shared.autoPauseOtherEnabled {
            if tab == .youtube, let mv = musicWebView {
                mv.evaluateJavaScript("window.__tubeStreamForcePause && window.__tubeStreamForcePause();", completionHandler: nil)
            } else if tab == .youtubeMusic {
                youtubeWebView.evaluateJavaScript("window.__tubeStreamForcePause && window.__tubeStreamForcePause();", completionHandler: nil)
            }
        }

        if isPlaying || tab == lastPlayingTab {
            if isPlaying { lastPlayingTab = tab }
            let state = NowPlayingState(
                tab: tab,
                title: title,
                artist: artist,
                artworkURL: artwork,
                duration: duration,
                currentTime: currentTime,
                isPlaying: isPlaying,
                playbackRate: rate
            )
            lastNowPlaying = state
            MediaBridge.shared.update(state: state)
            notifyStatusObservers()
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        syncConfig(to: webView)
        updateNavigationButtons()
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        updateNavigationButtons()
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        if let targetFrame = navigationAction.targetFrame, !targetFrame.isMainFrame {
            if url.scheme?.lowercased() == "file" {
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
            return
        }

        if URLValidator.isAllowedInAppNavigationURL(url) {
            decisionHandler(.allow)
            return
        }

        if navigationAction.navigationType == .linkActivated && URLValidator.isSafeExternalURL(url) {
            NSWorkspace.shared.open(url)
        }
        decisionHandler(.cancel)
    }

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url {
            if URLValidator.isAllowedInAppNavigationURL(url) {
                let popup = PopupWindowController(configuration: configuration, parentWindow: window)
                popup.webView.navigationDelegate = self
                popup.webView.uiDelegate = self
                popup.onClose = { [weak self] closed in
                    self?.popupControllers.removeAll { $0 === closed }
                }
                popup.showWindow(self)
                popupControllers.append(popup)
                return popup.webView
            } else {
                if URLValidator.isSafeExternalURL(url) {
                    NSWorkspace.shared.open(url)
                }
                return nil
            }
        }
        guard let srcURL = webView.url, URLValidator.isAllowedInAppNavigationURL(srcURL) else {
            return nil
        }
        let popup = PopupWindowController(configuration: configuration, parentWindow: window)
        popup.webView.navigationDelegate = self
        popup.webView.uiDelegate = self
        popup.onClose = { [weak self] closed in
            self?.popupControllers.removeAll { $0 === closed }
        }
        popup.showWindow(self)
        popupControllers.append(popup)
        return popup.webView
    }

    func webViewDidClose(_ webView: WKWebView) {
        if let idx = popupControllers.firstIndex(where: { $0.webView === webView }) {
            popupControllers.remove(at: idx).close()
        }
    }
}

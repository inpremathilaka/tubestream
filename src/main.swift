import Cocoa
import WebKit
import ServiceManagement

// MARK: - Weak WKScriptMessageHandler Wrapper

final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var delegate: WKScriptMessageHandler?
    init(_ delegate: WKScriptMessageHandler) {
        self.delegate = delegate
    }
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        delegate?.userContentController(userContentController, didReceive: message)
    }
}

// MARK: - Popup Window Controller (Google OAuth / target=_blank)

@MainActor
final class PopupWindowController: NSWindowController, NSWindowDelegate {
    let webView: WKWebView

    init(configuration: WKWebViewConfiguration, parentWindow: NSWindow?) {
        self.webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 680), configuration: configuration)
        self.webView.customUserAgent = kSafariUserAgent

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 680),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sign In — TubeStream"
        window.contentView = self.webView
        window.isReleasedWhenClosed = false
        if let parent = parentWindow {
            let f = parent.frame
            window.setFrameOrigin(NSPoint(x: f.midX - 260, y: f.midY - 340))
        } else {
            window.center()
        }

        super.init(window: window)
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

// MARK: - Main Window Controller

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

    // Sleep Timer
    private var sleepTimer: Timer?
    private var sleepEndDate: Date?
    var onStatusUpdate: ((NowPlayingState?, String?) -> Void)?
    private var lastNowPlaying: NowPlayingState?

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

    // MARK: - Window Close = Background Mode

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

    // MARK: - Setup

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
            source: makeTubeStreamUserScript(tabRawValue: tab.rawValue),
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: false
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
        webView.setValue(false, forKey: "drawsBackground")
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

    // MARK: - Toolbar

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
        return [
            ToolbarID.navGroup,
            .flexibleSpace,
            ToolbarID.serviceTabs,
            .flexibleSpace,
            ToolbarID.actionsGroup
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        return toolbarDefaultItemIdentifiers(toolbar)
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

    // MARK: - Config Sync & Theme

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
        if let url = URL(string: query), let host = url.host?.lowercased(), (host.contains("youtube.com") || host == "youtu.be") {
            let targetTab: ServiceTab = host.contains("music.youtube.com") ? .youtubeMusic : .youtube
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
        guard let url = activeWebView.url,
              let host = url.host?.lowercased(),
              (host.contains("youtube.com") || host == "youtu.be") else {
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
        guard let commaIdx = dataURL.firstIndex(of: ",") else { return }
        let base64Str = String(dataURL[dataURL.index(after: commaIdx)...])
        guard let data = Data(base64Encoded: base64Str) else { return }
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
        let escaped = message.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "'", with: "\\'")
        activeWebView.evaluateJavaScript("window.__tubeStreamToast && window.__tubeStreamToast('\(escaped)');", completionHandler: nil)
    }

    // MARK: - Download Current Video / Audio

    @objc func downloadCurrentMedia() {
        guard let url = activeWebView.url,
              let host = url.host?.lowercased(),
              (host.contains("youtube.com") || host == "youtu.be") else {
            showToast("Download karanna video/song ekak open karanna")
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

    // MARK: - Tab & Navigation Actions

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

    // MARK: - Clipboard URL Opener

    @objc func openLinkFromClipboard() {
        guard let raw = NSPasteboard.general.string(forType: .string) else {
            showToast("Clipboard eke link ekak na")
            return
        }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let matches = detector?.matches(in: raw, range: NSRange(raw.startIndex..., in: raw)) ?? []
        let ytURL = matches.compactMap { $0.url }.first { url in
            guard let host = url.host?.lowercased() else { return false }
            return host.contains("youtube.com") || host == "youtu.be"
        }

        guard let targetURL = ytURL else {
            showToast("Valid YouTube link ekak hambune na")
            return
        }

        let isMusic = targetURL.host?.lowercased().contains("music.youtube.com") == true
        switchToTab(isMusic ? .youtubeMusic : .youtube)
        activeWebView.load(URLRequest(url: targetURL))
        showAndFocusWindow()
        showToast("Opening \(isMusic ? "YouTube Music" : "YouTube") link...")
    }

    // MARK: - Compact Mini-Player Mode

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

    // MARK: - PiP, Always on Top, Toggles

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

    // MARK: - Quality & Speed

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

    // MARK: - Sleep Timer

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

    // MARK: - Playback Controls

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

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "tubeStream",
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

    // MARK: - WKNavigationDelegate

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
        if navigationAction.navigationType == .linkActivated, let host = url.host?.lowercased() {
            let allowed = ["youtube.com", "youtu.be", "google.com", "gstatic.com", "googleapis.com", "googleusercontent.com"]
            let isInternal = allowed.contains { host == $0 || host.hasSuffix(".\($0)") }
            if !isInternal {
                NSWorkspace.shared.open(url)
                decisionHandler(.cancel)
                return
            }
        }
        decisionHandler(.allow)
    }

    // MARK: - WKUIDelegate

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = navigationAction.request.url, let host = url.host?.lowercased() {
            if host.contains("accounts.google.com") || host.contains("youtube.com") || host.contains("google.com") {
                let popup = PopupWindowController(configuration: configuration, parentWindow: window)
                popup.webView.uiDelegate = self
                popup.showWindow(self)
                popupControllers.append(popup)
                return popup.webView
            } else {
                NSWorkspace.shared.open(url)
                return nil
            }
        }
        let popup = PopupWindowController(configuration: configuration, parentWindow: window)
        popup.webView.uiDelegate = self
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

// MARK: - Menu Bar Mini-Player Controller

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

// MARK: - App Delegate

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
        // Silent auto-update check 4 seconds after launch
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) {
            Task { @MainActor in
                AppUpdater.shared.checkForUpdates(silent: true) { msg in
                    controller.showToast(msg)
                }
            }
        }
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

        // YouTube UI Theme Submenu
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

        // YouTube UI Layout Submenu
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

        // Bookmarks
        playMenu.addItem(withTitle: "Add Timestamped Bookmark...", action: #selector(MainWindowController.addCurrentBookmark), keyEquivalent: "b")
        let showBmItem = playMenu.addItem(withTitle: "Bookmarks Manager", action: #selector(MainWindowController.showBookmarksWindow), keyEquivalent: "B")
        showBmItem.keyEquivalentModifierMask = [.command, .shift]
        playMenu.addItem(.separator())

        // Audio Equalizer & Volume Booster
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

        // A-B Section Looper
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

        // Speed submenu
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

        // Quality submenu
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

        // Sleep Timer submenu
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

// MARK: - Entry Point

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}

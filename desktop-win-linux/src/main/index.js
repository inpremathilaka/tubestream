const {
  app,
  BrowserWindow,
  WebContentsView,
  Tray,
  globalShortcut,
  ipcMain,
  clipboard,
  shell,
  dialog,
  nativeImage
} = require('electron');
const { autoUpdater } = require('electron-updater');
const path = require('path');
const fs = require('fs');
const { buildInjectedScript } = require('./injected-loader');
const { Downloader } = require('./downloader');
const { buildAppMenu, buildTrayMenu } = require('./menu');
const {
  DEFAULT_CONFIG,
  loadSettings,
  saveSettings,
  loadBookmarks,
  saveBookmarks,
  loadCustomCSS,
  saveCustomCSS
} = require('./settings-store');
const {
  isYouTubeURL,
  isYouTubeMusicURL,
  isAllowedInAppURL,
  isSafeExternalURL,
  isPathInsideDir
} = require('./url-validator');

const TOOLBAR_HEIGHT = 44;
const HOME_URLS = ['https://www.youtube.com', 'https://music.youtube.com'];
const PNG_MAGIC = Buffer.from([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
const PRELOAD_PATH = path.join(__dirname, '../preload/preload.js');
const RENDERER_DIR = path.join(__dirname, '../renderer');
const ASSETS_DIR = path.join(__dirname, '../../assets');

const LOCAL_WEB_PREFS = {
  preload: PRELOAD_PATH,
  contextIsolation: true,
  nodeIntegration: false,
  sandbox: true
};
const REMOTE_WEB_PREFS = {
  contextIsolation: true,
  nodeIntegration: false,
  sandbox: true
};

let mainWin = null;
let downloadsWin = null;
let tray = null;
let views = [null, null];
let attachedView = null;
let currentTab = 0;
let isQuitting = false;
let sleepTimer = null;
let isCompact = false;
let savedBounds = null;
let cfg = { ...DEFAULT_CONFIG };
let bookmarks = [];

function settingsPath() { return path.join(app.getPath('userData'), 'settings.json'); }
function bookmarksPath() { return path.join(app.getPath('userData'), 'bookmarks.json'); }
function customCSSPath() { return path.join(app.getPath('userData'), 'custom.css'); }

function lockLocalWindow(win) {
  win.webContents.on('will-navigate', (e) => e.preventDefault());
  win.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
}

function attachRemoteNavigationGuards(webContents) {
  webContents.setWindowOpenHandler(({ url }) => {
    if (isAllowedInAppURL(url)) {
      return {
        action: 'allow',
        overrideBrowserWindowOptions: {
          webPreferences: REMOTE_WEB_PREFS
        }
      };
    }
    if (isSafeExternalURL(url)) {
      shell.openExternal(url);
    }
    return { action: 'deny' };
  });

  webContents.on('will-navigate', (e, url) => {
    if (!isAllowedInAppURL(url)) {
      e.preventDefault();
      if (isSafeExternalURL(url)) {
        shell.openExternal(url);
      }
    }
  });

  webContents.on('did-create-window', (childWin) => {
    attachRemoteNavigationGuards(childWin.webContents);
  });
}

const downloader = new Downloader((state) => {
  if (downloadsWin && !downloadsWin.isDestroyed()) {
    downloadsWin.webContents.send('dl-state', state);
  }
  pushToolbarState();
});

function activeView() {
  return views[currentTab] || views[0];
}

function evalInActiveView(js) {
  const v = activeView();
  if (!v) return;
  v.webContents.executeJavaScript(js).catch(() => {});
}

function pushToolbarState() {
  if (!mainWin || mainWin.isDestroyed()) return;
  const activeDownloads = downloader.items.filter(i => i.status === 'downloading' || i.status === 'processing').length;
  mainWin.webContents.send('toolbar-state', {
    tab: currentTab,
    focusMode: cfg.focusMode,
    alwaysOnTop: cfg.alwaysOnTop,
    adSkip: cfg.adSkip,
    activeDownloads
  });
}

function refreshMenu() {
  if (!mainWin || mainWin.isDestroyed()) return;
  buildAppMenu({
    app,
    cfg,
    openQuickSearchPrompt,
    promptDownloadCurrent,
    openDownloadsWindow,
    captureSnapshot,
    openFromClipboard,
    addBookmark,
    openBookmarksWindow,
    openCustomCSSEditor,
    switchTab,
    syncConfigToViews,
    toggleCompact,
    togglePin,
    sendMediaCmd,
    evalInActiveView,
    setSleepTimer,
    checkForUpdates,
    showToast,
    quitApp
  });
}

function syncConfigToViews() {
  saveSettings(settingsPath(), cfg);
  const js = `window.__tubeStreamApplyConfig && window.__tubeStreamApplyConfig(${JSON.stringify(cfg)});`;
  views.forEach(v => { if (v) v.webContents.executeJavaScript(js).catch(() => {}); });
  pushToolbarState();
  refreshMenu();
}

function showToast(msg) {
  evalInActiveView(`window.__tubeStreamToast && window.__tubeStreamToast(${JSON.stringify(msg)});`);
}

function resizeActiveView() {
  if (!mainWin || !activeView()) return;
  const [w, h] = mainWin.getContentSize();
  activeView().setBounds({ x: 0, y: TOOLBAR_HEIGHT, width: w, height: Math.max(100, h - TOOLBAR_HEIGHT) });
}

function createView(tabIdx) {
  const view = new WebContentsView({
    webPreferences: REMOTE_WEB_PREFS
  });
  view.webContents.setUserAgent(view.webContents.getUserAgent().replace(/Electron\/[\d.]+\s/, ''));
  view.webContents.loadURL(HOME_URLS[tabIdx]);
  view.webContents.on('did-finish-load', () => {
    try {
      const script = buildInjectedScript(tabIdx, {
        isPackaged: app.isPackaged,
        resourcesPath: process.resourcesPath
      });
      view.webContents.executeJavaScript(script).catch(() => {});
    } catch (_) {}
    syncConfigToViews();
  });
  attachRemoteNavigationGuards(view.webContents);
  views[tabIdx] = view;
  return view;
}

function switchTab(idx) {
  const targetIdx = idx === 1 ? 1 : 0;
  currentTab = targetIdx;
  if (!views[targetIdx]) createView(targetIdx);
  const nextView = views[targetIdx];
  if (attachedView && attachedView !== nextView) {
    mainWin.contentView.removeChildView(attachedView);
  }
  if (attachedView !== nextView) {
    mainWin.contentView.addChildView(nextView);
    attachedView = nextView;
  }
  resizeActiveView();
  syncConfigToViews();
  mainWin.setTitle(targetIdx === 0 ? 'YouTube — TubeStream' : 'YouTube Music — TubeStream');
}

function captureSnapshot() {
  const v = activeView();
  if (!v) return;
  v.webContents.executeJavaScript('window.__tsCaptureSnapshotDataURL && window.__tsCaptureSnapshotDataURL();').then((dataURL) => {
    if (typeof dataURL !== 'string' || !dataURL.startsWith('data:image/png;base64,') || dataURL.length > 25_000_000) {
      showToast('No active video frame to capture');
      return;
    }
    const b64 = dataURL.slice('data:image/png;base64,'.length);
    if (!b64) return;
    const buf = Buffer.from(b64, 'base64');
    if (buf.length > 20_000_000 || buf.length < PNG_MAGIC.length || !buf.subarray(0, PNG_MAGIC.length).equals(PNG_MAGIC)) {
      showToast('Invalid snapshot image data');
      return;
    }
    const dir = path.join(downloader.downloadsDir, 'Snapshots');
    fs.mkdirSync(dir, { recursive: true });
    const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
    const filePath = path.join(dir, `TubeStream_${stamp}.png`);
    fs.writeFileSync(filePath, buf);
    showToast('Snapshot saved: Downloads/TubeStream/Snapshots/');
  }).catch(() => showToast('Snapshot failed'));
}

function openQuickSearchPrompt() {
  const win = new BrowserWindow({
    width: 480, height: 150, parent: mainWin, modal: false, resizable: false,
    backgroundColor: '#16161c', title: 'Quick Search — TubeStream',
    webPreferences: LOCAL_WEB_PREFS
  });
  win.setMenuBarVisibility(false);
  lockLocalWindow(win);
  win.loadFile(path.join(RENDERER_DIR, 'quick-search.html'));
  win.webContents.on('did-finish-load', () => {
    win.webContents.send('quick-search-init', { tab: currentTab });
  });
}

function addBookmark() {
  const v = activeView();
  if (!v) return;
  const url = v.webContents.getURL();
  if (!isYouTubeURL(url)) {
    showToast('Open a YouTube video first to bookmark');
    return;
  }
  const title = (v.webContents.getTitle() || url).replace(/ - YouTube( Music)?$/, '');
  v.webContents.executeJavaScript('(() => { const v = document.querySelector("video"); return v ? Math.floor(v.currentTime || 0) : 0; })()').then((sec) => {
    const t = Math.max(0, Number(sec) || 0);
    bookmarks.unshift({ id: String(Date.now()), title, url, seconds: t, tab: currentTab });
    saveBookmarks(bookmarksPath(), bookmarks);
    const m = Math.floor(t / 60), s = t % 60;
    showToast(`Bookmarked @ ${m}:${s < 10 ? '0' : ''}${s}`);
  }).catch(() => {});
}

function openBookmarksWindow() {
  const win = new BrowserWindow({
    width: 520, height: 400, backgroundColor: '#141418', title: 'Timestamped Bookmarks — TubeStream',
    webPreferences: LOCAL_WEB_PREFS
  });
  win.setMenuBarVisibility(false);
  lockLocalWindow(win);
  win.loadFile(path.join(RENDERER_DIR, 'bookmarks.html'));
  win.webContents.on('did-finish-load', () => {
    win.webContents.send('bookmarks-data', bookmarks);
  });
}

function openCustomCSSEditor() {
  const win = new BrowserWindow({
    width: 540, height: 380, backgroundColor: '#141418', title: 'Custom CSS — TubeStream',
    webPreferences: LOCAL_WEB_PREFS
  });
  win.setMenuBarVisibility(false);
  lockLocalWindow(win);
  win.loadFile(path.join(RENDERER_DIR, 'custom-css.html'));
  win.webContents.on('did-finish-load', () => {
    win.webContents.send('custom-css-data', cfg.customCSS);
  });
}

function openDownloadsWindow(promptTarget) {
  if (!downloadsWin || downloadsWin.isDestroyed()) {
    downloadsWin = new BrowserWindow({
      width: 580,
      height: 480,
      backgroundColor: '#121216',
      title: 'Downloads — TubeStream',
      icon: path.join(ASSETS_DIR, 'icon.png'),
      webPreferences: LOCAL_WEB_PREFS
    });
    downloadsWin.setMenuBarVisibility(false);
    lockLocalWindow(downloadsWin);
    downloadsWin.loadFile(path.join(RENDERER_DIR, 'downloads.html'));
    downloadsWin.webContents.on('did-finish-load', () => {
      downloadsWin.webContents.send('dl-state', downloader.getState());
      if (promptTarget) downloadsWin.webContents.send('dl-prompt', promptTarget);
    });
  } else {
    downloadsWin.show();
    downloadsWin.focus();
    if (promptTarget) downloadsWin.webContents.send('dl-prompt', promptTarget);
  }
}

function promptDownloadCurrent() {
  const v = activeView();
  if (!v) return;
  const url = v.webContents.getURL();
  if (!isYouTubeURL(url)) {
    showToast('Open a YouTube video or song to download');
    return;
  }
  const title = (v.webContents.getTitle() || '').replace(/ - YouTube( Music)?$/, '');
  openDownloadsWindow({ url, title });
}

function openFromClipboard() {
  const raw = (clipboard.readText() || '').trim();
  const tokens = raw.split(/\s+/);
  let target = null;
  for (const tok of tokens) {
    if (isYouTubeURL(tok)) {
      target = new URL(tok).toString();
      break;
    }
  }
  if (!target) {
    showToast('No valid YouTube link found in clipboard');
    return;
  }
  const isMusic = isYouTubeMusicURL(target);
  switchTab(isMusic ? 1 : 0);
  activeView().webContents.loadURL(target);
  mainWin.show();
  showToast(`Opening ${isMusic ? 'YouTube Music' : 'YouTube'} link...`);
}

function setSleepTimer(mins) {
  if (sleepTimer) { clearTimeout(sleepTimer); sleepTimer = null; }
  if (!mins) { showToast('Sleep Timer cancelled'); return; }
  showToast(`Sleep Timer set: ${mins} min`);
  sleepTimer = setTimeout(() => {
    views.forEach(v => {
      if (v) v.webContents.executeJavaScript("window.__tubeStreamForcePause && window.__tubeStreamForcePause();").catch(() => {});
    });
    showToast('Sleep Timer ended — Playback paused');
  }, mins * 60 * 1000);
}

function sendMediaCmd(cmd) {
  const scripts = {
    playpause: "const b = document.querySelector('.ytp-play-button, #play-pause-button'); if (b) b.click(); else { const v = document.querySelector('video'); if (v) v.paused ? v.play() : v.pause(); }",
    next: "const b = document.querySelector('.ytp-next-button, .next-button'); if (b) b.click();",
    prev: "const b = document.querySelector('.ytp-prev-button, .previous-button'); if (b) b.click();"
  };
  if (scripts[cmd]) {
    evalInActiveView(`(function(){${scripts[cmd]}})()`);
  }
}

function toggleCompact() {
  if (!isCompact) {
    savedBounds = mainWin.getBounds();
    mainWin.setSize(400, 520);
    isCompact = true;
    showToast('Compact Mini-Player ON');
  } else {
    if (savedBounds) mainWin.setBounds(savedBounds);
    isCompact = false;
    showToast('Full Window Restored');
  }
}

function togglePin() {
  cfg.alwaysOnTop = !cfg.alwaysOnTop;
  mainWin.setAlwaysOnTop(cfg.alwaysOnTop);
  saveSettings(settingsPath(), cfg);
  refreshMenu();
  pushToolbarState();
  showToast(`Always on Top: ${cfg.alwaysOnTop ? 'ON' : 'OFF'}`);
}

function quitApp() {
  isQuitting = true;
  app.quit();
}

function checkForUpdates(silent) {
  if (!app.isPackaged) {
    if (!silent) dialog.showMessageBox(mainWin, { message: 'Auto-updater runs in packaged builds (from GitHub Releases).' });
    return;
  }
  autoUpdater.checkForUpdatesAndNotify().catch(() => {
    if (!silent) showToast('Update check failed');
  });
}

function setupAutoUpdater() {
  autoUpdater.autoDownload = true;
  autoUpdater.on('update-available', (info) => showToast(`Update v${info.version} downloading...`));
  autoUpdater.on('update-downloaded', (info) => {
    dialog.showMessageBox(mainWin, {
      type: 'info',
      title: 'Update Ready',
      message: `TubeStream v${info.version} downloaded! Restart now to install?`,
      buttons: ['Restart & Install', 'Later']
    }).then(({ response }) => {
      if (response === 0) {
        isQuitting = true;
        autoUpdater.quitAndInstall();
      }
    });
  });
}

function createMainWindow() {
  mainWin = new BrowserWindow({
    width: 1280,
    height: 820,
    minWidth: 380,
    minHeight: 360,
    backgroundColor: '#0f0f0f',
    title: 'TubeStream',
    icon: path.join(ASSETS_DIR, 'icon.png'),
    webPreferences: LOCAL_WEB_PREFS
  });
  if (cfg.alwaysOnTop) mainWin.setAlwaysOnTop(true);

  lockLocalWindow(mainWin);
  mainWin.loadFile(path.join(RENDERER_DIR, 'toolbar.html'));
  mainWin.on('resize', resizeActiveView);
  mainWin.on('close', (e) => {
    if (!isQuitting) { e.preventDefault(); mainWin.hide(); }
  });

  switchTab(0);
  refreshMenu();

  const trayIconPath = path.join(ASSETS_DIR, 'tray-icon.png');
  const trayImage = fs.existsSync(trayIconPath) ? nativeImage.createFromPath(trayIconPath) : nativeImage.createEmpty();
  tray = new Tray(trayImage);
  tray.setToolTip('TubeStream');
  tray.setContextMenu(buildTrayMenu({
    toggleMainWindow: () => mainWin.isVisible() ? mainWin.hide() : mainWin.show(),
    sendMediaCmd,
    openDownloadsWindow,
    checkForUpdates,
    quitApp
  }));
}

ipcMain.on('switch-tab', (_e, idx) => switchTab(idx));
ipcMain.on('nav-back', () => activeView()?.webContents.goBack());
ipcMain.on('nav-forward', () => activeView()?.webContents.goForward());
ipcMain.on('nav-reload', () => activeView()?.webContents.reload());
ipcMain.on('nav-home', () => activeView()?.webContents.loadURL(HOME_URLS[currentTab]));
ipcMain.on('prompt-download', promptDownloadCurrent);
ipcMain.on('open-downloads', () => openDownloadsWindow(null));
ipcMain.on('open-clipboard', openFromClipboard);
ipcMain.on('toggle-focus', () => { cfg.focusMode = !cfg.focusMode; syncConfigToViews(); });
ipcMain.on('toggle-compact', toggleCompact);
ipcMain.on('toggle-pin', togglePin);
ipcMain.on('toggle-adskip', () => { cfg.adSkip = !cfg.adSkip; syncConfigToViews(); });

ipcMain.handle('dl-get-state', () => downloader.getState());
ipcMain.on('dl-start', (_e, payload) => {
  const { url, title, optionId, playlist, embedMetadata } = payload || {};
  if (typeof url !== 'string' || url.startsWith('-') || !isYouTubeURL(url)) {
    showToast('Invalid YouTube URL');
    return;
  }
  downloader.start(url, title, optionId, { playlist: !!playlist, embedMetadata: !!embedMetadata });
});
ipcMain.on('dl-cancel', (_e, id) => downloader.cancel(id));
ipcMain.on('dl-clear', () => downloader.clearFinished());
ipcMain.on('dl-refresh', () => downloader.scanDisk());
ipcMain.on('dl-open-folder', () => shell.openPath(downloader.downloadsDir));
ipcMain.on('dl-reveal', (_e, filePath) => {
  if (typeof filePath === 'string' && isPathInsideDir(filePath, downloader.downloadsDir)) {
    shell.showItemInFolder(filePath);
  }
});
ipcMain.on('quick-search-submit', (_e, payload) => {
  const { q, tab } = payload || {};
  if (typeof q !== 'string' || !q.trim()) return;
  if (isYouTubeURL(q)) {
    const u = new URL(q);
    switchTab(isYouTubeMusicURL(u) ? 1 : 0);
    activeView().webContents.loadURL(u.toString());
    return;
  }
  switchTab(tab === 1 ? 1 : 0);
  const target = tab === 1
    ? new URL('/search?q=' + encodeURIComponent(q), HOME_URLS[1])
    : new URL('/results?search_query=' + encodeURIComponent(q), HOME_URLS[0]);
  activeView().webContents.loadURL(target.toString());
});
ipcMain.on('bookmark-open', (_e, id) => {
  const bm = bookmarks.find(b => b.id === id);
  if (!bm || !isYouTubeURL(bm.url)) return;
  try {
    const u = new URL(bm.url);
    if (bm.seconds > 0) u.searchParams.set('t', bm.seconds + 's');
    switchTab(bm.tab === 1 ? 1 : 0);
    activeView().webContents.loadURL(u.toString());
    mainWin.show();
  } catch (_) {}
});
ipcMain.on('custom-css-save', (_e, css) => {
  cfg.customCSS = typeof css === 'string' ? css : '';
  saveCustomCSS(customCSSPath(), cfg.customCSS);
  syncConfigToViews();
  showToast(cfg.customCSS ? 'Custom CSS applied!' : 'Custom CSS cleared');
});

app.whenReady().then(() => {
  cfg = loadSettings(settingsPath());
  cfg.customCSS = loadCustomCSS(customCSSPath());
  bookmarks = loadBookmarks(bookmarksPath());
  createMainWindow();
  setupAutoUpdater();

  globalShortcut.register('Control+Alt+Space', () => sendMediaCmd('playpause'));
  globalShortcut.register('Control+Alt+Right', () => sendMediaCmd('next'));
  globalShortcut.register('Control+Alt+Left', () => sendMediaCmd('prev'));
  globalShortcut.register('Control+Alt+T', () => mainWin.isVisible() ? mainWin.hide() : mainWin.show());

  setTimeout(() => checkForUpdates(true), 4000);
});

app.on('will-quit', () => globalShortcut.unregisterAll());

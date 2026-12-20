const { app, BrowserWindow, BrowserView, Menu, Tray, globalShortcut, ipcMain, clipboard, shell, dialog, nativeImage } = require('electron');
const { autoUpdater } = require('electron-updater');
const path = require('path');
const fs = require('fs');
const buildInjectedScript = require('./injected');
const { Downloader } = require('./downloader');

const TOOLBAR_HEIGHT = 44;
const HOME_URLS = ['https://www.youtube.com', 'https://music.youtube.com'];

let mainWin = null;
let downloadsWin = null;
let tray = null;
let views = [null, null];
let currentTab = 0;
let isQuitting = false;
let sleepTimer = null;
let isCompact = false;
let savedBounds = null;

const cfg = {
  adSkip: true,
  hideShorts: false,
  quality: 'auto',
  playbackRate: 1.0,
  uiTheme: 'default',
  focusMode: false,
  hideComments: false,
  hideSidebar: false,
  cleanUI: false,
  alwaysOnTop: false,
  eqPreset: 'flat',
  volumeBoost: 1.0,
  audioOnly: false,
  customCSS: ''
};

let bookmarks = [];
function bookmarksPath() { return path.join(app.getPath('userData'), 'bookmarks.json'); }
function loadBookmarks() {
  try { bookmarks = JSON.parse(fs.readFileSync(bookmarksPath(), 'utf8')); } catch (_) { bookmarks = []; }
}
function saveBookmarks() {
  try { fs.writeFileSync(bookmarksPath(), JSON.stringify(bookmarks, null, 2)); } catch (_) {}
}
function customCSSPath() { return path.join(app.getPath('userData'), 'custom.css'); }
function loadCustomCSS() {
  try { cfg.customCSS = fs.readFileSync(customCSSPath(), 'utf8'); } catch (_) { cfg.customCSS = ''; }
}

function captureSnapshot() {
  const v = activeView();
  if (!v) return;
  v.webContents.executeJavaScript('window.__tsCaptureSnapshotDataURL && window.__tsCaptureSnapshotDataURL();').then((dataURL) => {
    if (!dataURL) { showToast('No active video frame to capture'); return; }
    const b64 = dataURL.split(',')[1];
    if (!b64) return;
    const dir = path.join(downloader.downloadsDir, 'Snapshots');
    fs.mkdirSync(dir, { recursive: true });
    const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
    const filePath = path.join(dir, `TubeStream_${stamp}.png`);
    fs.writeFileSync(filePath, Buffer.from(b64, 'base64'));
    showToast('Snapshot saved: Downloads/TubeStream/Snapshots/');
  }).catch(() => showToast('Snapshot failed'));
}

function openQuickSearchPrompt() {
  const win = new BrowserWindow({
    width: 480, height: 150, parent: mainWin, modal: false, resizable: false,
    backgroundColor: '#16161c', title: 'Quick Search — TubeStream',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true }
  });
  win.setMenuBarVisibility(false);
  const html = `<!DOCTYPE html><html><body style="background:#16161c;color:#fff;font-family:system-ui;padding:14px;display:flex;flex-direction:column;gap:10px">` +
    `<input id="q" autofocus placeholder="Search YouTube / Music, or paste a URL..." style="padding:8px 10px;border-radius:8px;border:1px solid #333;background:#222;color:#fff;font-size:14px" />` +
    `<div style="display:flex;justify-content:space-between;align-items:center">` +
    `<select id="t" style="padding:5px 8px;border-radius:6px;background:#222;color:#fff;border:1px solid #333"><option value="0" ${currentTab === 0 ? 'selected' : ''}>YouTube</option><option value="1" ${currentTab === 1 ? 'selected' : ''}>YouTube Music</option></select>` +
    `<button onclick="go()" style="padding:6px 14px;border-radius:6px;background:#e11d48;color:#fff;border:none;cursor:pointer">Go</button></div>` +
    `<script>function go(){const q=document.getElementById('q').value.trim();if(q)window.tubeStream.send('quick-search-submit',{q,tab:Number(document.getElementById('t').value)});window.close();}` +
    `document.getElementById('q').addEventListener('keydown',e=>{if(e.key==='Enter')go();if(e.key==='Escape')window.close();});</script></body></html>`;
  win.loadURL('data:text/html;charset=utf-8,' + encodeURIComponent(html));
}

function addBookmark() {
  const v = activeView();
  if (!v) return;
  const url = v.webContents.getURL();
  const title = (v.webContents.getTitle() || url).replace(/ - YouTube( Music)?$/, '');
  v.webContents.executeJavaScript('(() => { const v = document.querySelector("video"); return v ? Math.floor(v.currentTime || 0) : 0; })()').then((sec) => {
    const t = Number(sec) || 0;
    bookmarks.unshift({ id: String(Date.now()), title, url, seconds: t, tab: currentTab });
    saveBookmarks();
    const m = Math.floor(t / 60), s = t % 60;
    showToast(`Bookmarked @ ${m}:${s < 10 ? '0' : ''}${s}`);
  }).catch(() => {});
}

function openBookmarksWindow() {
  const win = new BrowserWindow({
    width: 520, height: 400, backgroundColor: '#141418', title: 'Timestamped Bookmarks — TubeStream',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true }
  });
  win.setMenuBarVisibility(false);
  const rows = bookmarks.map(b => {
    const m = Math.floor(b.seconds / 60), s = b.seconds % 60;
    const ts = `${m}:${s < 10 ? '0' : ''}${s}`;
    return `<div style="background:#1e1e26;padding:10px;border-radius:8px;display:flex;justify-content:space-between;align-items:center;gap:8px">` +
      `<div style="overflow:hidden"><div style="font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">[${ts}] ${b.title.replace(/</g,'&lt;')}</div></div>` +
      `<button onclick="window.tubeStream.send('bookmark-open','${b.id}')" style="padding:4px 10px;border-radius:6px;background:#e11d48;color:#fff;border:none;cursor:pointer">Jump</button></div>`;
  }).join('') || '<p style="color:#9ca3af;text-align:center;margin-top:40px">No bookmarks yet. Press Ctrl+B while watching a video.</p>';
  const html = `<!DOCTYPE html><html><body style="background:#141418;color:#fff;font-family:system-ui;padding:12px;display:flex;flex-direction:column;gap:8px">${rows}</body></html>`;
  win.loadURL('data:text/html;charset=utf-8,' + encodeURIComponent(html));
}

function openCustomCSSEditor() {
  const win = new BrowserWindow({
    width: 540, height: 380, backgroundColor: '#141418', title: 'Custom CSS — TubeStream',
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true }
  });
  win.setMenuBarVisibility(false);
  const safeCSS = cfg.customCSS.replace(/</g, '&lt;');
  const html = `<!DOCTYPE html><html><body style="background:#141418;color:#fff;font-family:system-ui;padding:12px;display:flex;flex-direction:column;gap:8px;height:100vh;box-sizing:border-box">` +
    `<textarea id="c" style="flex:1;background:#1c1c24;color:#fff;border:1px solid #333;border-radius:8px;padding:10px;font-family:monospace">${safeCSS}</textarea>` +
    `<div style="display:flex;justify-content:flex-end;gap:8px"><button onclick="window.tubeStream.send('custom-css-save','');window.close()" style="padding:6px 12px;border-radius:6px;background:#333;color:#fff;border:none">Clear</button>` +
    `<button onclick="window.tubeStream.send('custom-css-save',document.getElementById('c').value);window.close()" style="padding:6px 12px;border-radius:6px;background:#e11d48;color:#fff;border:none">Apply & Save</button></div></body></html>`;
  win.loadURL('data:text/html;charset=utf-8,' + encodeURIComponent(html));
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

function syncConfigToViews() {
  const js = `window.__tubeStreamApplyConfig && window.__tubeStreamApplyConfig(${JSON.stringify(cfg)});`;
  views.forEach(v => { if (v) v.webContents.executeJavaScript(js).catch(() => {}); });
  pushToolbarState();
}

function showToast(msg) {
  const v = activeView();
  if (v) v.webContents.executeJavaScript(`window.__tubeStreamToast && window.__tubeStreamToast(${JSON.stringify(msg)});`).catch(() => {});
}

function resizeActiveView() {
  if (!mainWin || !activeView()) return;
  const [w, h] = mainWin.getContentSize();
  activeView().setBounds({ x: 0, y: TOOLBAR_HEIGHT, width: w, height: Math.max(100, h - TOOLBAR_HEIGHT) });
}

function createView(tabIdx) {
  const view = new BrowserView({
    webPreferences: { contextIsolation: true, sandbox: true }
  });
  view.webContents.setUserAgent(view.webContents.getUserAgent().replace(/Electron\/[\d.]+\s/, ''));
  view.webContents.loadURL(HOME_URLS[tabIdx]);
  view.webContents.on('did-finish-load', () => {
    view.webContents.executeJavaScript(buildInjectedScript(tabIdx)).catch(() => {});
    syncConfigToViews();
  });
  view.webContents.setWindowOpenHandler(({ url }) => {
    try {
      const host = new URL(url).hostname.toLowerCase();
      if (host.includes('accounts.google.com') || host.includes('youtube.com') || host.includes('google.com')) {
        return { action: 'allow' };
      }
    } catch (_) {}
    shell.openExternal(url);
    return { action: 'deny' };
  });
  views[tabIdx] = view;
  return view;
}

function switchTab(idx) {
  currentTab = idx;
  if (!views[idx]) createView(idx);
  mainWin.setBrowserView(views[idx]);
  resizeActiveView();
  syncConfigToViews();
  mainWin.setTitle(idx === 0 ? 'YouTube — TubeStream' : 'YouTube Music — TubeStream');
}

function openDownloadsWindow(promptTarget) {
  if (!downloadsWin || downloadsWin.isDestroyed()) {
    downloadsWin = new BrowserWindow({
      width: 580,
      height: 480,
      backgroundColor: '#121216',
      title: 'Downloads — TubeStream',
      webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true }
    });
    downloadsWin.setMenuBarVisibility(false);
    downloadsWin.loadFile(path.join(__dirname, 'downloads.html'));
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
  try {
    const host = new URL(url).hostname.toLowerCase();
    if (!host.includes('youtube.com') && host !== 'youtu.be') {
      showToast('Download karanna video/song ekak open karanna');
      return;
    }
  } catch (_) {
    showToast('Download karanna video/song ekak open karanna');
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
    try {
      const parsed = new URL(tok);
      const host = parsed.hostname.toLowerCase();
      if (host.includes('youtube.com') || host === 'youtu.be') {
        target = parsed.toString();
        break;
      }
    } catch (_) {}
  }
  if (!target) { showToast('Valid YouTube link ekak clipboard eke na'); return; }
  const isMusic = target.includes('music.youtube.com');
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
      if (v) v.webContents.executeJavaScript("document.querySelectorAll('video').forEach(x => x.pause());").catch(() => {});
    });
    showToast('Sleep Timer ended — Playback paused');
  }, mins * 60 * 1000);
}

function buildAppMenu() {
  const loginSettings = app.getLoginItemSettings ? app.getLoginItemSettings() : { openAtLogin: false };
  const template = [
    {
      label: 'File',
      submenu: [
        { label: 'Quick Search...', accelerator: 'CmdOrCtrl+K', click: openQuickSearchPrompt },
        { type: 'separator' },
        { label: 'Download Current Video / Audio...', accelerator: 'CmdOrCtrl+D', click: promptDownloadCurrent },
        { label: 'Downloads Manager', accelerator: 'CmdOrCtrl+Alt+L', click: () => openDownloadsWindow(null) },
        { label: 'Save Clean Video Snapshot (PNG)', accelerator: 'CmdOrCtrl+Shift+S', click: captureSnapshot },
        { label: 'Open Link from Clipboard', accelerator: 'CmdOrCtrl+Shift+V', click: openFromClipboard },
        { type: 'separator' },
        { label: 'Add Timestamped Bookmark', accelerator: 'CmdOrCtrl+B', click: addBookmark },
        { label: 'Bookmarks Manager', accelerator: 'CmdOrCtrl+Shift+B', click: openBookmarksWindow },
        { type: 'separator' },
        { label: 'Launch at Login', type: 'checkbox', checked: !!loginSettings.openAtLogin, click: (item) => { app.setLoginItemSettings({ openAtLogin: item.checked }); showToast(`Launch at Login: ${item.checked ? 'ON' : 'OFF'}`); } },
        { label: 'Check for Updates...', click: () => checkForUpdates(false) },
        { type: 'separator' },
        { label: 'Quit TubeStream', accelerator: 'CmdOrCtrl+Q', click: () => { isQuitting = true; app.quit(); } }
      ]
    },
    {
      label: 'View',
      submenu: [
        { label: 'YouTube', accelerator: 'CmdOrCtrl+1', click: () => switchTab(0) },
        { label: 'YouTube Music', accelerator: 'CmdOrCtrl+2', click: () => switchTab(1) },
        { type: 'separator' },
        {
          label: 'YouTube UI Theme',
          submenu: ['default', 'oled', 'midnight', 'crimson'].map(t => ({
            label: { default: 'Default Dark', oled: 'True OLED Black', midnight: 'Midnight Glass', crimson: 'Cinema Crimson' }[t],
            type: 'radio',
            checked: cfg.uiTheme === t,
            click: () => { cfg.uiTheme = t; syncConfigToViews(); showToast(`Theme: ${t}`); }
          }))
        },
        {
          label: 'Customize YouTube UI',
          submenu: [
            { label: 'Focus / Zen Mode (Theater)', type: 'checkbox', checked: cfg.focusMode, accelerator: 'CmdOrCtrl+Shift+F', click: () => { cfg.focusMode = !cfg.focusMode; syncConfigToViews(); } },
            { label: 'Audio-Only Mode (Battery Saver)', type: 'checkbox', checked: cfg.audioOnly, click: () => { cfg.audioOnly = !cfg.audioOnly; syncConfigToViews(); showToast(`Audio-Only Mode: ${cfg.audioOnly ? 'ON' : 'OFF'}`); } },
            { type: 'separator' },
            { label: 'Hide Recommended Sidebar (Theater)', type: 'checkbox', checked: cfg.hideSidebar, click: () => { cfg.hideSidebar = !cfg.hideSidebar; syncConfigToViews(); } },
            { label: 'Hide YouTube Shorts', type: 'checkbox', checked: cfg.hideShorts, click: () => { cfg.hideShorts = !cfg.hideShorts; syncConfigToViews(); } },
            { label: 'Hide Comments', type: 'checkbox', checked: cfg.hideComments, click: () => { cfg.hideComments = !cfg.hideComments; syncConfigToViews(); } },
            { label: 'Clean Feed (Hide Promos)', type: 'checkbox', checked: cfg.cleanUI, click: () => { cfg.cleanUI = !cfg.cleanUI; syncConfigToViews(); } },
            { type: 'separator' },
            { label: 'Edit Custom CSS...', click: openCustomCSSEditor }
          ]
        },
        { type: 'separator' },
        { label: 'Compact Mini-Player', accelerator: 'CmdOrCtrl+Shift+M', click: toggleCompact },
        { label: 'Always on Top', accelerator: 'CmdOrCtrl+Shift+T', click: togglePin }
      ]
    },
    {
      label: 'Playback',
      submenu: [
        { label: 'Play / Pause', click: () => sendMediaCmd('playpause') },
        { label: 'Next Track', click: () => sendMediaCmd('next') },
        { label: 'Previous Track', click: () => sendMediaCmd('prev') },
        { type: 'separator' },
        {
          label: 'Audio Equalizer',
          submenu: [
            ['flat', 'Flat (Off)'], ['bassBoost', 'Bass Boost'], ['vocalClarity', 'Vocal Clarity'], ['acoustic', 'Acoustic'], ['lateNight', 'Late Night']
          ].map(([id, label]) => ({
            label, type: 'radio', checked: cfg.eqPreset === id,
            click: () => { cfg.eqPreset = id; syncConfigToViews(); showToast(`Audio EQ: ${label}`); }
          }))
        },
        {
          label: 'Volume Booster',
          submenu: [1.0, 1.5, 2.0, 2.5, 3.0].map(b => ({
            label: `${Math.round(b * 100)}%${b === 1.0 ? ' (Normal)' : ''}`, type: 'radio', checked: cfg.volumeBoost === b,
            click: () => { cfg.volumeBoost = b; syncConfigToViews(); showToast(`Volume Boost: ${Math.round(b * 100)}%`); }
          }))
        },
        {
          label: 'A–B Section Loop',
          submenu: [
            { label: 'Set Loop Start (A)', accelerator: 'CmdOrCtrl+Alt+1', click: () => activeView()?.webContents.executeJavaScript('window.__tsSetLoopA && window.__tsSetLoopA();').catch(() => {}) },
            { label: 'Set Loop End (B)', accelerator: 'CmdOrCtrl+Alt+2', click: () => activeView()?.webContents.executeJavaScript('window.__tsSetLoopB && window.__tsSetLoopB();').catch(() => {}) },
            { label: 'Clear A–B Loop', accelerator: 'CmdOrCtrl+Alt+0', click: () => activeView()?.webContents.executeJavaScript('window.__tsClearLoop && window.__tsClearLoop();').catch(() => {}) }
          ]
        },
        { type: 'separator' },
        {
          label: 'Playback Speed',
          submenu: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0].map(r => ({
            label: `${r}x`,
            click: () => { cfg.playbackRate = r; syncConfigToViews(); showToast(`Speed: ${r}x`); }
          }))
        },
        {
          label: 'Sleep Timer',
          submenu: [15, 30, 45, 60].map(m => ({ label: `${m} minutes`, click: () => setSleepTimer(m) }))
            .concat([{ type: 'separator' }, { label: 'Cancel Sleep Timer', click: () => setSleepTimer(0) }])
        },
        { type: 'separator' },
        { label: 'Auto-Skip Ads', type: 'checkbox', checked: cfg.adSkip, click: () => { cfg.adSkip = !cfg.adSkip; syncConfigToViews(); } }
      ]
    }
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

function sendMediaCmd(cmd) {
  const v = activeView();
  if (!v) return;
  const scripts = {
    playpause: "const b = document.querySelector('.ytp-play-button, #play-pause-button'); if (b) b.click(); else { const v = document.querySelector('video'); if (v) v.paused ? v.play() : v.pause(); }",
    next: "const b = document.querySelector('.ytp-next-button, .next-button'); if (b) b.click();",
    prev: "const b = document.querySelector('.ytp-prev-button, .previous-button'); if (b) b.click();"
  };
  v.webContents.executeJavaScript(`(function(){${scripts[cmd]}})()`).catch(() => {});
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
  pushToolbarState();
  showToast(`Always on Top: ${cfg.alwaysOnTop ? 'ON' : 'OFF'}`);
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
      if (response === 0) { isQuitting = true; autoUpdater.quitAndInstall(); }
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
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true }
  });

  mainWin.loadFile(path.join(__dirname, 'toolbar.html'));
  mainWin.on('resize', resizeActiveView);
  mainWin.on('close', (e) => {
    if (!isQuitting) { e.preventDefault(); mainWin.hide(); }
  });

  switchTab(0);
  buildAppMenu();

  tray = new Tray(nativeImage.createEmpty());
  tray.setToolTip('TubeStream');
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: 'Show / Hide TubeStream', click: () => mainWin.isVisible() ? mainWin.hide() : mainWin.show() },
    { type: 'separator' },
    { label: 'Play / Pause', click: () => sendMediaCmd('playpause') },
    { label: 'Next Track', click: () => sendMediaCmd('next') },
    { label: 'Previous Track', click: () => sendMediaCmd('prev') },
    { type: 'separator' },
    { label: 'Downloads Manager', click: () => openDownloadsWindow(null) },
    { label: 'Check for Updates...', click: () => checkForUpdates(false) },
    { type: 'separator' },
    { label: 'Quit TubeStream', click: () => { isQuitting = true; app.quit(); } }
  ]));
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
ipcMain.on('dl-start', (_e, { url, title, optionId, playlist, embedMetadata }) => downloader.start(url, title, optionId, { playlist, embedMetadata }));
ipcMain.on('dl-cancel', (_e, id) => downloader.cancel(id));
ipcMain.on('dl-clear', () => downloader.clearFinished());
ipcMain.on('dl-refresh', () => downloader.scanDisk());
ipcMain.on('dl-open-folder', () => shell.openPath(downloader.downloadsDir));
ipcMain.on('dl-reveal', (_e, filePath) => filePath && shell.showItemInFolder(filePath));
ipcMain.on('quick-search-submit', (_e, { q, tab }) => {
  try {
    const u = new URL(q);
    if (u.hostname.includes('youtube.com') || u.hostname === 'youtu.be') {
      switchTab(u.hostname.includes('music.youtube.com') ? 1 : 0);
      activeView().webContents.loadURL(u.toString());
      return;
    }
  } catch (_) {}
  switchTab(tab || 0);
  const target = tab === 1
    ? new URL('/search?q=' + encodeURIComponent(q), HOME_URLS[1])
    : new URL('/results?search_query=' + encodeURIComponent(q), HOME_URLS[0]);
  activeView().webContents.loadURL(target.toString());
});
ipcMain.on('bookmark-open', (_e, id) => {
  const bm = bookmarks.find(b => b.id === id);
  if (!bm) return;
  try {
    const u = new URL(bm.url);
    if (bm.seconds > 0) u.searchParams.set('t', bm.seconds + 's');
    switchTab(bm.tab || 0);
    activeView().webContents.loadURL(u.toString());
    mainWin.show();
  } catch (_) {}
});
ipcMain.on('custom-css-save', (_e, css) => {
  cfg.customCSS = css || '';
  try { fs.writeFileSync(customCSSPath(), cfg.customCSS); } catch (_) {}
  syncConfigToViews();
  showToast(cfg.customCSS ? 'Custom CSS applied!' : 'Custom CSS cleared');
});

app.whenReady().then(() => {
  loadBookmarks();
  loadCustomCSS();
  createMainWindow();
  setupAutoUpdater();

  globalShortcut.register('Control+Alt+Space', () => sendMediaCmd('playpause'));
  globalShortcut.register('Control+Alt+Right', () => sendMediaCmd('next'));
  globalShortcut.register('Control+Alt+Left', () => sendMediaCmd('prev'));
  globalShortcut.register('Control+Alt+T', () => mainWin.isVisible() ? mainWin.hide() : mainWin.show());

  setTimeout(() => checkForUpdates(true), 4000);
});

app.on('will-quit', () => globalShortcut.unregisterAll());

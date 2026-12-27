const { Menu } = require('electron');

const THEME_LABELS = {
  default: 'Default Dark',
  oled: 'True OLED Black',
  midnight: 'Midnight Glass',
  crimson: 'Cinema Crimson'
};

const EQ_OPTIONS = [
  ['flat', 'Flat (Default)'],
  ['bass', 'Bass Boost'],
  ['vocal', 'Vocal Clarity'],
  ['acoustic', 'Acoustic'],
  ['night', 'Late Night']
];

const QUALITY_OPTIONS = [
  ['auto', 'Auto'],
  ['highres', '4K (2160p)'],
  ['hd1440', '1440p'],
  ['hd1080', '1080p'],
  ['hd720', '720p']
];

function buildAppMenu(ctx) {
  const { app, cfg } = ctx;
  const loginSettings = app.getLoginItemSettings ? app.getLoginItemSettings() : { openAtLogin: false };
  const template = [
    {
      label: 'File',
      submenu: [
        { label: 'Quick Search...', accelerator: 'CmdOrCtrl+K', click: ctx.openQuickSearchPrompt },
        { type: 'separator' },
        { label: 'Download Current Video / Audio...', accelerator: 'CmdOrCtrl+D', click: ctx.promptDownloadCurrent },
        { label: 'Downloads Manager', accelerator: 'CmdOrCtrl+Alt+L', click: () => ctx.openDownloadsWindow(null) },
        { label: 'Save Clean Video Snapshot (PNG)', accelerator: 'CmdOrCtrl+Shift+S', click: ctx.captureSnapshot },
        { label: 'Open Link from Clipboard', accelerator: 'CmdOrCtrl+Shift+V', click: ctx.openFromClipboard },
        { type: 'separator' },
        { label: 'Add Timestamped Bookmark', accelerator: 'CmdOrCtrl+B', click: ctx.addBookmark },
        { label: 'Bookmarks Manager', accelerator: 'CmdOrCtrl+Shift+B', click: ctx.openBookmarksWindow },
        { type: 'separator' },
        {
          label: 'Launch at Login',
          type: 'checkbox',
          checked: !!loginSettings.openAtLogin,
          click: (item) => {
            app.setLoginItemSettings({ openAtLogin: item.checked });
            ctx.showToast(`Launch at Login: ${item.checked ? 'ON' : 'OFF'}`);
          }
        },
        { label: 'Check for Updates...', click: () => ctx.checkForUpdates(false) },
        { type: 'separator' },
        { label: 'Quit TubeStream', accelerator: 'CmdOrCtrl+Q', click: ctx.quitApp }
      ]
    },
    {
      label: 'View',
      submenu: [
        { label: 'YouTube', accelerator: 'CmdOrCtrl+1', click: () => ctx.switchTab(0) },
        { label: 'YouTube Music', accelerator: 'CmdOrCtrl+2', click: () => ctx.switchTab(1) },
        { type: 'separator' },
        {
          label: 'YouTube UI Theme',
          submenu: Object.entries(THEME_LABELS).map(([id, label]) => ({
            label,
            type: 'radio',
            checked: cfg.uiTheme === id,
            click: () => {
              cfg.uiTheme = id;
              ctx.syncConfigToViews();
              ctx.showToast(`Theme: ${label}`);
            }
          }))
        },
        {
          label: 'Customize YouTube UI',
          submenu: [
            { label: 'Focus / Zen Mode (Theater)', type: 'checkbox', checked: cfg.focusMode, accelerator: 'CmdOrCtrl+Shift+F', click: () => { cfg.focusMode = !cfg.focusMode; ctx.syncConfigToViews(); } },
            { label: 'Audio-Only Mode (Battery Saver)', type: 'checkbox', checked: cfg.audioOnly, click: () => { cfg.audioOnly = !cfg.audioOnly; ctx.syncConfigToViews(); ctx.showToast(`Audio-Only Mode: ${cfg.audioOnly ? 'ON' : 'OFF'}`); } },
            { type: 'separator' },
            { label: 'Hide Recommended Sidebar (Theater)', type: 'checkbox', checked: cfg.hideSidebar, click: () => { cfg.hideSidebar = !cfg.hideSidebar; ctx.syncConfigToViews(); } },
            { label: 'Hide YouTube Shorts', type: 'checkbox', checked: cfg.hideShorts, click: () => { cfg.hideShorts = !cfg.hideShorts; ctx.syncConfigToViews(); } },
            { label: 'Hide Comments', type: 'checkbox', checked: cfg.hideComments, click: () => { cfg.hideComments = !cfg.hideComments; ctx.syncConfigToViews(); } },
            { label: 'Clean Feed (Hide Promos)', type: 'checkbox', checked: cfg.cleanUI, click: () => { cfg.cleanUI = !cfg.cleanUI; ctx.syncConfigToViews(); } },
            { type: 'separator' },
            { label: 'Edit Custom CSS...', click: ctx.openCustomCSSEditor }
          ]
        },
        { type: 'separator' },
        { label: 'Compact Mini-Player', accelerator: 'CmdOrCtrl+Shift+M', click: ctx.toggleCompact },
        { label: 'Always on Top', accelerator: 'CmdOrCtrl+Shift+T', click: ctx.togglePin }
      ]
    },
    {
      label: 'Playback',
      submenu: [
        { label: 'Play / Pause', click: () => ctx.sendMediaCmd('playpause') },
        { label: 'Next Track', click: () => ctx.sendMediaCmd('next') },
        { label: 'Previous Track', click: () => ctx.sendMediaCmd('prev') },
        { type: 'separator' },
        {
          label: 'Audio Equalizer',
          submenu: EQ_OPTIONS.map(([id, label]) => ({
            label,
            type: 'radio',
            checked: cfg.eqPreset === id,
            click: () => {
              cfg.eqPreset = id;
              ctx.syncConfigToViews();
              ctx.showToast(`Audio EQ: ${label}`);
            }
          }))
        },
        {
          label: 'Volume Booster',
          submenu: [1.0, 1.5, 2.0, 2.5, 3.0].map((b) => ({
            label: `${Math.round(b * 100)}%${b === 1.0 ? ' (Normal)' : ''}`,
            type: 'radio',
            checked: Math.abs(cfg.volumeBoost - b) < 0.01,
            click: () => {
              cfg.volumeBoost = b;
              ctx.syncConfigToViews();
              ctx.showToast(`Volume Boost: ${Math.round(b * 100)}%`);
            }
          }))
        },
        {
          label: 'A–B Section Loop',
          submenu: [
            { label: 'Set Loop Start (A)', accelerator: 'CmdOrCtrl+Alt+1', click: () => ctx.evalInActiveView('window.__tsSetLoopA && window.__tsSetLoopA();') },
            { label: 'Set Loop End (B)', accelerator: 'CmdOrCtrl+Alt+2', click: () => ctx.evalInActiveView('window.__tsSetLoopB && window.__tsSetLoopB();') },
            { label: 'Clear A–B Loop', accelerator: 'CmdOrCtrl+Alt+0', click: () => ctx.evalInActiveView('window.__tsClearLoop && window.__tsClearLoop();') }
          ]
        },
        { type: 'separator' },
        {
          label: 'Default Video Quality',
          submenu: QUALITY_OPTIONS.map(([id, label]) => ({
            label,
            type: 'radio',
            checked: cfg.quality === id,
            click: () => {
              cfg.quality = id;
              ctx.syncConfigToViews();
              ctx.showToast(`Default Quality: ${label}`);
            }
          }))
        },
        {
          label: 'Playback Speed',
          submenu: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0, 2.5, 3.0].map((r) => ({
            label: `${r}x`,
            type: 'radio',
            checked: Math.abs(cfg.playbackRate - r) < 0.01,
            click: () => {
              cfg.playbackRate = r;
              ctx.syncConfigToViews();
              ctx.showToast(`Speed: ${r}x`);
            }
          }))
        },
        {
          label: 'Sleep Timer',
          submenu: [15, 30, 45, 60].map((m) => ({ label: `${m} minutes`, click: () => ctx.setSleepTimer(m) }))
            .concat([{ type: 'separator' }, { label: 'Cancel Sleep Timer', click: () => ctx.setSleepTimer(0) }])
        },
        { type: 'separator' },
        { label: 'Auto-Skip Ads', type: 'checkbox', checked: cfg.adSkip, click: () => { cfg.adSkip = !cfg.adSkip; ctx.syncConfigToViews(); } }
      ]
    }
  ];
  Menu.setApplicationMenu(Menu.buildFromTemplate(template));
}

function buildTrayMenu(ctx) {
  return Menu.buildFromTemplate([
    { label: 'Show / Hide TubeStream', click: ctx.toggleMainWindow },
    { type: 'separator' },
    { label: 'Play / Pause', click: () => ctx.sendMediaCmd('playpause') },
    { label: 'Next Track', click: () => ctx.sendMediaCmd('next') },
    { label: 'Previous Track', click: () => ctx.sendMediaCmd('prev') },
    { type: 'separator' },
    { label: 'Downloads Manager', click: () => ctx.openDownloadsWindow(null) },
    { label: 'Check for Updates...', click: () => ctx.checkForUpdates(false) },
    { type: 'separator' },
    { label: 'Quit TubeStream', click: ctx.quitApp }
  ]);
}

module.exports = { buildAppMenu, buildTrayMenu };

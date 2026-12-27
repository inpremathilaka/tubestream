const fs = require('fs');

const DEFAULT_CONFIG = Object.freeze({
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
});

const BOOL_KEYS = [
  'adSkip',
  'hideShorts',
  'focusMode',
  'hideComments',
  'hideSidebar',
  'cleanUI',
  'alwaysOnTop',
  'audioOnly'
];

const VALID_THEMES = new Set(['default', 'oled', 'midnight', 'crimson']);
const VALID_QUALITIES = new Set(['auto', 'highres', 'hd1440', 'hd1080', 'hd720']);
const VALID_EQ = new Set(['flat', 'bass', 'vocal', 'acoustic', 'night']);
const EQ_LEGACY_MAP = Object.freeze({
  bassBoost: 'bass',
  vocalClarity: 'vocal',
  lateNight: 'night'
});

function sanitizeSettings(raw) {
  const out = { ...DEFAULT_CONFIG };
  if (!raw || typeof raw !== 'object') return out;

  for (const k of BOOL_KEYS) {
    if (typeof raw[k] === 'boolean') out[k] = raw[k];
  }
  if (typeof raw.uiTheme === 'string' && VALID_THEMES.has(raw.uiTheme)) {
    out.uiTheme = raw.uiTheme;
  }
  if (typeof raw.quality === 'string' && VALID_QUALITIES.has(raw.quality)) {
    out.quality = raw.quality;
  }
  if (typeof raw.eqPreset === 'string') {
    const mapped = EQ_LEGACY_MAP[raw.eqPreset] || raw.eqPreset;
    if (VALID_EQ.has(mapped)) out.eqPreset = mapped;
  }
  if (typeof raw.playbackRate === 'number' && Number.isFinite(raw.playbackRate)) {
    out.playbackRate = Math.max(0.25, Math.min(4.0, raw.playbackRate));
  }
  if (typeof raw.volumeBoost === 'number' && Number.isFinite(raw.volumeBoost)) {
    out.volumeBoost = Math.max(1.0, Math.min(3.0, raw.volumeBoost));
  }
  return out;
}

function loadSettings(filePath) {
  try {
    const raw = JSON.parse(fs.readFileSync(filePath, 'utf8'));
    return sanitizeSettings(raw);
  } catch (_) {
    return { ...DEFAULT_CONFIG };
  }
}

function saveSettings(filePath, cfg) {
  try {
    const persisted = sanitizeSettings(cfg);
    delete persisted.customCSS;
    fs.writeFileSync(filePath, JSON.stringify(persisted, null, 2));
  } catch (_) {}
}

function loadBookmarks(filePath) {
  try {
    const parsed = JSON.parse(fs.readFileSync(filePath, 'utf8'));
    return Array.isArray(parsed) ? parsed : [];
  } catch (_) {
    return [];
  }
}

function saveBookmarks(filePath, bookmarks) {
  try {
    fs.writeFileSync(filePath, JSON.stringify(Array.isArray(bookmarks) ? bookmarks : [], null, 2));
  } catch (_) {}
}

function loadCustomCSS(filePath) {
  try {
    return fs.readFileSync(filePath, 'utf8');
  } catch (_) {
    return '';
  }
}

function saveCustomCSS(filePath, css) {
  try {
    fs.writeFileSync(filePath, typeof css === 'string' ? css : '');
  } catch (_) {}
}

module.exports = {
  DEFAULT_CONFIG,
  sanitizeSettings,
  loadSettings,
  saveSettings,
  loadBookmarks,
  saveBookmarks,
  loadCustomCSS,
  saveCustomCSS
};

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {
  DEFAULT_CONFIG,
  sanitizeSettings,
  loadSettings,
  saveSettings
} = require('../src/main/settings-store');

test('sanitizeSettings migrates legacy EQ keys and clamps out-of-range values', () => {
  const s = sanitizeSettings({
    eqPreset: 'bassBoost',
    uiTheme: 'oled',
    volumeBoost: 99,
    playbackRate: 0.01,
    focusMode: true,
    hideShorts: 'not-a-bool'
  });
  assert.equal(s.eqPreset, 'bass');
  assert.equal(s.uiTheme, 'oled');
  assert.equal(s.volumeBoost, 3.0);
  assert.equal(s.playbackRate, 0.25);
  assert.equal(s.focusMode, true);
  assert.equal(s.hideShorts, DEFAULT_CONFIG.hideShorts);
});

test('settings roundtrip persists cleanly on disk', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'ts-settings-'));
  const file = path.join(dir, 'settings.json');
  try {
    saveSettings(file, { ...DEFAULT_CONFIG, uiTheme: 'crimson', eqPreset: 'vocal', quality: 'hd1080', alwaysOnTop: true });
    const loaded = loadSettings(file);
    assert.equal(loaded.uiTheme, 'crimson');
    assert.equal(loaded.eqPreset, 'vocal');
    assert.equal(loaded.quality, 'hd1080');
    assert.equal(loaded.alwaysOnTop, true);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
});

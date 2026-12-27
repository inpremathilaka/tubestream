const test = require('node:test');
const assert = require('node:assert/strict');
const { buildInjectedScript } = require('../src/main/injected-loader');

test('loads shared web-inject.js with valid JS syntax and required hooks', () => {
  const script = buildInjectedScript();
  assert.ok(script.includes('__tubeStreamApplyConfig'));
  assert.ok(script.includes('__tsCaptureSnapshotDataURL'));
  assert.ok(script.includes('__tsCaptureSnapshot'));
  assert.ok(script.includes('__tsSetLoopA'));
  assert.ok(script.includes('applyQualityIfNeeded'));
  assert.ok(!script.includes('ytmusic-'));
  assert.doesNotThrow(() => new Function(script));
});

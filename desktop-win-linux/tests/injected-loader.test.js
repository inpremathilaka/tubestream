const test = require('node:test');
const assert = require('node:assert/strict');
const { buildInjectedScript } = require('../src/main/injected-loader');

test('loads shared web-inject.js with valid JS syntax and required hooks', () => {
  for (const idx of [0, 1]) {
    const script = buildInjectedScript(idx);
    assert.ok(script.startsWith(`window.__tubeStreamTab = ${idx};\n`));
    assert.ok(script.includes('__tubeStreamApplyConfig'));
    assert.ok(script.includes('__tsCaptureSnapshotDataURL'));
    assert.ok(script.includes('__tsCaptureSnapshot'));
    assert.ok(script.includes('__tsSetLoopA'));
    assert.ok(script.includes('applyQualityIfNeeded'));
    assert.doesNotThrow(() => new Function(script));
  }
});

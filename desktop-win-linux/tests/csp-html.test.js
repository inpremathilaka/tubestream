const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const RENDERER_DIR = path.resolve(__dirname, '../src/renderer');
const HTML_FILES = ['toolbar.html', 'downloads.html', 'quick-search.html', 'bookmarks.html', 'custom-css.html'];

test('all renderer HTML files enforce CSP and avoid inline scripts/handlers', () => {
  for (const f of HTML_FILES) {
    const content = fs.readFileSync(path.join(RENDERER_DIR, f), 'utf8');
    assert.ok(content.includes('Content-Security-Policy'), `Missing CSP in ${f}`);
    assert.ok(!/\bonclick\s*=/i.test(content), `Inline onclick found in ${f}`);
    assert.ok(!/<script(?![^>]*\bsrc=)/i.test(content), `Inline <script> found in ${f}`);
  }
});

test('Electron main uses WebContentsView instead of deprecated BrowserView', () => {
  const indexSrc = fs.readFileSync(path.resolve(__dirname, '../src/main/index.js'), 'utf8');
  assert.ok(indexSrc.includes('WebContentsView'));
  assert.ok(!indexSrc.includes('BrowserView'));
});

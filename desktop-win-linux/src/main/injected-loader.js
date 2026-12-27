const fs = require('fs');
const path = require('path');

function getInjectedScriptPath(isPackaged = false, resourcesPath = '') {
  if (isPackaged && resourcesPath) {
    return path.join(resourcesPath, 'web-inject.js');
  }
  return path.resolve(__dirname, '../../../shared/web-inject.js');
}

function buildInjectedScript(tabIndex, opts = {}) {
  const scriptPath = opts.scriptPath || getInjectedScriptPath(!!opts.isPackaged, opts.resourcesPath);
  const raw = fs.readFileSync(scriptPath, 'utf8');
  const idx = tabIndex === 1 ? 1 : 0;
  return `window.__tubeStreamTab = ${idx};\n${raw}`;
}

module.exports = {
  getInjectedScriptPath,
  buildInjectedScript
};

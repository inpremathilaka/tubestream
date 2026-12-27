const fs = require('fs');
const path = require('path');

function getInjectedScriptPath(isPackaged = false, resourcesPath = '') {
  if (isPackaged && resourcesPath) {
    return path.join(resourcesPath, 'web-inject.js');
  }
  return path.resolve(__dirname, '../../../shared/web-inject.js');
}

function buildInjectedScript(opts = {}) {
  const scriptPath = opts.scriptPath || getInjectedScriptPath(!!opts.isPackaged, opts.resourcesPath);
  return fs.readFileSync(scriptPath, 'utf8');
}

module.exports = {
  getInjectedScriptPath,
  buildInjectedScript
};

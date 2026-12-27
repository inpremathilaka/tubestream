const { contextBridge, ipcRenderer } = require('electron');

const ALLOWED_SEND_CHANNELS = new Set([
  'switch-tab',
  'nav-back',
  'nav-forward',
  'nav-reload',
  'nav-home',
  'prompt-download',
  'open-downloads',
  'open-clipboard',
  'toggle-focus',
  'toggle-compact',
  'toggle-pin',
  'toggle-adskip',
  'dl-start',
  'dl-cancel',
  'dl-clear',
  'dl-refresh',
  'dl-open-folder',
  'dl-reveal',
  'quick-search-submit',
  'bookmark-open',
  'custom-css-save'
]);

const ALLOWED_INVOKE_CHANNELS = new Set([
  'dl-get-state'
]);

const ALLOWED_RECEIVE_CHANNELS = new Set([
  'toolbar-state',
  'dl-state',
  'dl-prompt',
  'bookmarks-data',
  'custom-css-data',
  'quick-search-init'
]);

contextBridge.exposeInMainWorld('tubeStream', {
  send: (channel, data) => {
    if (!ALLOWED_SEND_CHANNELS.has(channel)) {
      throw new Error(`Blocked IPC send channel: ${String(channel)}`);
    }
    ipcRenderer.send(channel, data);
  },
  invoke: (channel, data) => {
    if (!ALLOWED_INVOKE_CHANNELS.has(channel)) {
      return Promise.reject(new Error(`Blocked IPC invoke channel: ${String(channel)}`));
    }
    return ipcRenderer.invoke(channel, data);
  },
  on: (channel, fn) => {
    if (!ALLOWED_RECEIVE_CHANNELS.has(channel) || typeof fn !== 'function') {
      return () => {};
    }
    const listener = (_event, ...args) => fn(...args);
    ipcRenderer.on(channel, listener);
    return () => ipcRenderer.removeListener(channel, listener);
  }
});

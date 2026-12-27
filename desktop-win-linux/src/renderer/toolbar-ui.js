document.querySelectorAll('button[data-action]').forEach((btn) => {
  btn.addEventListener('click', () => {
    window.tubeStream.send(btn.dataset.action);
  });
});

window.tubeStream.on('toolbar-state', (s) => {
  document.getElementById('btn-focus').classList.toggle('on', !!s.focusMode);
  document.getElementById('btn-pin').classList.toggle('on', !!s.alwaysOnTop);
  document.getElementById('btn-adskip').classList.toggle('on', !!s.adSkip);
  document.getElementById('btn-dl-list').textContent = s.activeDownloads > 0 ? `📥 (${s.activeDownloads})` : '📥 List';
});

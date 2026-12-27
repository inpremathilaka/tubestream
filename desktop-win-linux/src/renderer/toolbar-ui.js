document.querySelectorAll('button[data-action]').forEach((btn) => {
  btn.addEventListener('click', () => {
    const action = btn.dataset.action;
    if (action === 'switch-tab') {
      window.tubeStream.send('switch-tab', Number(btn.dataset.tab));
    } else {
      window.tubeStream.send(action);
    }
  });
});

window.tubeStream.on('toolbar-state', (s) => {
  document.getElementById('tab-yt').classList.toggle('active', s.tab === 0);
  document.getElementById('tab-ytm').classList.toggle('active', s.tab === 1);
  document.getElementById('btn-focus').classList.toggle('on', !!s.focusMode);
  document.getElementById('btn-pin').classList.toggle('on', !!s.alwaysOnTop);
  document.getElementById('btn-adskip').classList.toggle('on', !!s.adSkip);
  document.getElementById('btn-dl-list').textContent = s.activeDownloads > 0 ? `📥 (${s.activeDownloads})` : '📥 List';
});

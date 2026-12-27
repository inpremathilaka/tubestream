function renderBookmarks(bookmarks) {
  const list = document.getElementById('list');
  list.textContent = '';

  if (!Array.isArray(bookmarks) || bookmarks.length === 0) {
    const empty = document.createElement('p');
    empty.style.color = '#9ca3af';
    empty.style.textAlign = 'center';
    empty.style.marginTop = '40px';
    empty.textContent = 'No bookmarks yet. Press Ctrl+B while watching a video.';
    list.appendChild(empty);
    return;
  }

  bookmarks.forEach((b) => {
    const secs = Math.max(0, Math.floor(Number(b.seconds) || 0));
    const m = Math.floor(secs / 60);
    const s = secs % 60;
    const ts = `${m}:${s < 10 ? '0' : ''}${s}`;

    const row = document.createElement('div');
    row.style.cssText = 'background:#1e1e26;padding:10px;border-radius:8px;display:flex;justify-content:space-between;align-items:center;gap:8px';

    const left = document.createElement('div');
    left.style.overflow = 'hidden';

    const title = document.createElement('div');
    title.style.cssText = 'font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis';
    title.textContent = `[${ts}] ${String(b.title || '')}`;
    left.appendChild(title);

    const btn = document.createElement('button');
    btn.textContent = 'Jump';
    btn.style.cssText = 'padding:4px 10px;border-radius:6px;background:#e11d48;color:#fff;border:none;cursor:pointer';
    btn.addEventListener('click', () => {
      window.tubeStream.send('bookmark-open', String(b.id || ''));
    });

    row.appendChild(left);
    row.appendChild(btn);
    list.appendChild(row);
  });
}

window.tubeStream.on('bookmarks-data', (data) => {
  renderBookmarks(data);
});

let state = { items: [], options: [] };
let filter = 'all';
let pendingTarget = null;

function setFilter(f) {
  filter = f;
  ['all', 'ongoing', 'done'].forEach((k) => {
    document.getElementById(`f-${k}`).classList.toggle('active', k === f);
  });
  render();
}

function hidePicker() {
  pendingTarget = null;
  document.getElementById('picker').classList.remove('show');
}

function startSelected() {
  if (!pendingTarget) return;
  const optId = document.getElementById('quality-select').value;
  const playlist = document.getElementById('opt-playlist').checked;
  const embedMetadata = document.getElementById('opt-metadata').checked;
  window.tubeStream.send('dl-start', {
    url: pendingTarget.url,
    title: pendingTarget.title,
    optionId: optId,
    playlist,
    embedMetadata
  });
  hidePicker();
}

function populateOptions(options) {
  const sel = document.getElementById('quality-select');
  if (sel.options.length > 0 || !Array.isArray(options)) return;
  options.forEach((o) => {
    const el = document.createElement('option');
    el.value = o.id;
    el.textContent = o.label;
    if (o.id === '1080p') el.selected = true;
    sel.appendChild(el);
  });
}

function render() {
  const list = document.getElementById('list');
  const allItems = Array.isArray(state.items) ? state.items : [];
  const items = allItems.filter((i) => {
    const ongoing = i.status === 'downloading' || i.status === 'processing';
    if (filter === 'ongoing') return ongoing;
    if (filter === 'done') return !ongoing;
    return true;
  });

  const activeCount = allItems.filter((i) => i.status === 'downloading' || i.status === 'processing').length;
  document.getElementById('summary').textContent = activeCount > 0
    ? `${activeCount} ongoing • ${allItems.length} total`
    : `${allItems.length} downloads`;

  list.textContent = '';

  if (!items.length) {
    const empty = document.createElement('div');
    empty.className = 'empty';
    empty.textContent = 'No downloads yet. Open a video and press Ctrl+D to download.';
    list.appendChild(empty);
    return;
  }

  items.forEach((i) => {
    const ongoing = i.status === 'downloading' || i.status === 'processing';

    const card = document.createElement('div');
    card.className = 'card';

    const info = document.createElement('div');
    info.className = 'info';

    const titleEl = document.createElement('div');
    titleEl.className = 'title';
    titleEl.textContent = String(i.title || '');
    info.appendChild(titleEl);

    const subEl = document.createElement('div');
    subEl.className = 'sub';
    subEl.textContent = `[${i.badge || ''}] ${i.sizeText ? `${i.sizeText} • ` : ''}${i.detail || ''}`;
    info.appendChild(subEl);

    if (ongoing) {
      const barWrap = document.createElement('div');
      barWrap.className = 'bar-wrap';
      const bar = document.createElement('div');
      bar.className = 'bar';
      const pct = Math.max(4, Math.min(100, Number(i.progress) || 0));
      bar.style.width = `${pct}%`;
      barWrap.appendChild(bar);
      info.appendChild(barWrap);
    }

    const actionBtn = document.createElement('button');
    if (ongoing) {
      actionBtn.textContent = '✕';
      actionBtn.title = 'Cancel';
      actionBtn.addEventListener('click', () => {
        window.tubeStream.send('dl-cancel', String(i.id || ''));
      });
    } else {
      actionBtn.textContent = '📁';
      actionBtn.title = 'Show in Folder';
      actionBtn.addEventListener('click', () => {
        if (i.filePath) {
          window.tubeStream.send('dl-reveal', String(i.filePath));
        }
      });
    }

    card.appendChild(info);
    card.appendChild(actionBtn);
    list.appendChild(card);
  });
}

document.getElementById('btn-start-dl').addEventListener('click', startSelected);
document.getElementById('btn-cancel-picker').addEventListener('click', hidePicker);
document.getElementById('btn-refresh').addEventListener('click', () => window.tubeStream.send('dl-refresh'));
document.getElementById('btn-clear').addEventListener('click', () => window.tubeStream.send('dl-clear'));
document.getElementById('btn-open-folder').addEventListener('click', () => window.tubeStream.send('dl-open-folder'));
document.querySelectorAll('button[data-filter]').forEach((btn) => {
  btn.addEventListener('click', () => setFilter(btn.dataset.filter));
});

window.tubeStream.on('dl-state', (s) => {
  state = s;
  populateOptions(s.options);
  render();
});

window.tubeStream.on('dl-prompt', (target) => {
  pendingTarget = target;
  document.getElementById('picker-title').textContent = `Download: ${target.title || target.url}`;
  document.getElementById('opt-playlist').checked = String(target.url || '').includes('list=');
  document.getElementById('picker').classList.add('show');
});

window.tubeStream.invoke('dl-get-state').then((s) => {
  state = s;
  populateOptions(s.options);
  render();
});

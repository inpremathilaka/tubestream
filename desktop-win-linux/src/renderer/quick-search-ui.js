const queryInput = document.getElementById('q');
const tabSelect = document.getElementById('t');

function submitSearch() {
  const q = queryInput.value.trim();
  if (q) {
    window.tubeStream.send('quick-search-submit', { q, tab: Number(tabSelect.value) });
  }
  window.close();
}

document.getElementById('btn-go').addEventListener('click', submitSearch);
queryInput.addEventListener('keydown', (e) => {
  if (e.key === 'Enter') submitSearch();
  if (e.key === 'Escape') window.close();
});

window.tubeStream.on('quick-search-init', (payload) => {
  const tab = payload && payload.tab === 1 ? '1' : '0';
  tabSelect.value = tab;
  queryInput.focus();
});

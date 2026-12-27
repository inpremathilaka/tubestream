const queryInput = document.getElementById('q');

function submitSearch() {
  const q = queryInput.value.trim();
  if (q) {
    window.tubeStream.send('quick-search-submit', { q });
  }
  window.close();
}

document.getElementById('btn-go').addEventListener('click', submitSearch);
queryInput.addEventListener('keydown', (e) => {
  if (e.key === 'Enter') submitSearch();
  if (e.key === 'Escape') window.close();
});

queryInput.focus();

const textarea = document.getElementById('c');

window.tubeStream.on('custom-css-data', (css) => {
  textarea.value = typeof css === 'string' ? css : '';
});

document.getElementById('btn-clear').addEventListener('click', () => {
  window.tubeStream.send('custom-css-save', '');
  window.close();
});

document.getElementById('btn-save').addEventListener('click', () => {
  window.tubeStream.send('custom-css-save', textarea.value);
  window.close();
});

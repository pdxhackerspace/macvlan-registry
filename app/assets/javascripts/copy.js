// Copy buttons next to addresses (ApplicationHelper#copyable). The buttons are
// rendered hidden, so without JavaScript the page is the same as before.
//
// The Clipboard API needs HTTPS or localhost, and this app is also served over
// plain HTTP on a LAN, so when it is missing or refuses, select the address and
// use the older copy command.
// https://developer.mozilla.org/en-US/docs/Web/API/Clipboard/writeText
// https://developer.mozilla.org/en-US/docs/Web/API/Document/execCommand#copy
(() => {
  const show = (button, text) => {
    button.textContent = text;
    clearTimeout(button.copyTimer);
    button.copyTimer = setTimeout(() => { button.textContent = 'Copy'; }, 1500);
  };

  const copySelection = (button) => {
    const value = button.parentElement.querySelector('.copyable-value');
    const selection = window.getSelection();
    const range = document.createRange();
    range.selectNodeContents(value);
    selection.removeAllRanges();
    selection.addRange(range);
    try {
      return document.execCommand('copy');
    } catch {
      return false;
    }
  };

  const copy = (button) => {
    const fallback = () => show(button, copySelection(button) ? 'Copied' : 'Failed');
    if (!navigator.clipboard) return fallback();
    return navigator.clipboard.writeText(button.dataset.copy).then(() => show(button, 'Copied'), fallback);
  };

  document.querySelectorAll('button[data-copy]').forEach((button) => { button.hidden = false; });

  document.addEventListener('click', (event) => {
    const button = event.target.closest('button[data-copy]');
    if (button) copy(button);
  });
})();

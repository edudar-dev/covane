// Takes a reader to the row the address names: opens the folders above it, which not
// every browser does itself, and drops whatever hides it.
(() => {
  const reveal = () => {
    const row = location.hash.startsWith('#test-') && document.getElementById(location.hash.slice(1));
    if (!row) return;
    if (row.closest('[hidden]')) {
      const search = document.querySelector('#test-search');
      search.value = '';
      document.querySelector('#failed-only').checked = false;
      search.dispatchEvent(new Event('input'));
    }
    // Back and Forward can name a row outside the selected group.
    if (row.closest('[hidden]')) document.querySelector('[data-group-filter="all"]').click();
    for (let folder = row.closest('details'); folder; folder = folder.parentElement.closest('details')) {
      folder.open = true;
    }
    row.tabIndex = -1;
    row.focus({ preventScroll: true });
    row.scrollIntoView();
  };
  // A second visit to the same row leaves the address unchanged, without a hashchange.
  document.querySelectorAll('.slowest a').forEach(link => link.addEventListener('click', () => {
    if (link.hash === location.hash) reveal();
  }));
  addEventListener('hashchange', reveal);
  reveal();
})();

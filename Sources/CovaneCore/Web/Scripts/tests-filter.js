(() => {
  const controls = document.querySelector('.test-filters');
  if (!controls) return;
  controls.hidden = false;
  const noMatches = document.querySelector('#no-test-matches');
  const search = document.querySelector('#test-search');
  const failed = document.querySelector('#failed-only');
  const buttons = [...controls.querySelectorAll('[data-group-filter]')];
  const summaries = [...document.querySelectorAll('[data-summary-group]')];
  let selected = 'all';
  const showSummary = () => summaries.forEach(summary => {
    summary.hidden = summary.dataset.summaryGroup !== selected;
    const label = summary.querySelector('.summary-scope');
    if (label) label.hidden = true;
  });
  showSummary();
  const filterNode = (node, prefix, query, failuresOnly) => {
    const label = node.querySelector(':scope > summary').textContent;
    const nextPrefix = prefix ? `${prefix} ${label}` : label;
    const directCases = [...node.querySelectorAll(':scope > ul > li')];
    directCases.forEach(row => {
      row.hidden = (failuresOnly && !row.classList.contains('failed')) ||
        !`${nextPrefix} ${row.textContent}`.toLocaleLowerCase().includes(query);
    });
    const children = [...node.querySelectorAll(':scope > .package, :scope > .suite')];
    const hasVisibleChild = children.map(child => filterNode(child, nextPrefix, query, failuresOnly)).some(Boolean);
    node.hidden = directCases.every(row => row.hidden) && !hasVisibleChild;
    if (query || failuresOnly) node.open = !node.hidden;
    return !node.hidden;
  };
  const apply = () => {
    const query = search.value.trim().toLocaleLowerCase();
    const failuresOnly = failed.checked;
    const sections = [...document.querySelectorAll('[data-test-group]')];
    sections.forEach(section => {
      const groupMatches = selected === 'all' || section.dataset.testGroup === selected;
      if (section.classList.contains('test-group')) {
        const entries = [...section.querySelectorAll(':scope > .package, :scope > .suite')];
        const hasVisibleEntry = entries.map(entry => filterNode(entry, '', query, failuresOnly)).some(Boolean);
        section.hidden = !groupMatches || !hasVisibleEntry;
      } else {
        section.hidden = !groupMatches || !section.textContent.toLocaleLowerCase().includes(query);
      }
    });
    const failures = document.querySelector('.failures');
    if (failures) failures.hidden = [...failures.querySelectorAll('[data-test-group]')].every(row => row.hidden);
    noMatches.hidden = sections.some(section => !section.hidden);
    const allPassed = summaries.some(summary => !summary.hidden && summary.querySelector('.all-passed'));
    noMatches.textContent = failuresOnly && !query && allPassed
      ? 'All tests passed.' : 'No tests match the filters.';
  };
  buttons.forEach(button => button.addEventListener('click', () => {
    selected = button.dataset.groupFilter;
    buttons.forEach(other => other.setAttribute('aria-pressed', String(other === button)));
    showSummary();
    apply();
  }));
  failed.addEventListener('change', apply);
  search.addEventListener('input', apply);
})();

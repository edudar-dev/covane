(() => {
  const controls = document.querySelector('.test-filters');
  controls.hidden = false;
  const search = document.querySelector('#test-search');
  const failed = document.querySelector('#failed-only');
  const buttons = [...controls.querySelectorAll('[data-group-filter]')];
  let selected = 'all';
  const apply = () => {
    const query = search.value.trim().toLocaleLowerCase();
    const failuresOnly = failed.checked;
    document.querySelectorAll('[data-test-group]').forEach(section => {
      const groupMatches = selected === 'all' || section.dataset.testGroup === selected;
      if (section.classList.contains('test-group')) {
        section.querySelectorAll('.suite').forEach(suite => {
          const suiteName = suite.querySelector('summary').textContent;
          const cases = [...suite.querySelectorAll('li')];
          cases.forEach(row => {
            row.hidden = (failuresOnly && !row.classList.contains('failed')) ||
              !(suiteName + ' ' + row.textContent).toLocaleLowerCase().includes(query);
          });
          suite.hidden = cases.every(row => row.hidden);
          if (query || failuresOnly) suite.open = !suite.hidden;
        });
        section.hidden = !groupMatches || [...section.querySelectorAll('.suite')].every(suite => suite.hidden);
      } else {
        section.hidden = !groupMatches || !section.textContent.toLocaleLowerCase().includes(query);
      }
    });
    const failures = document.querySelector('.failures');
    if (failures) failures.hidden = [...failures.querySelectorAll('[data-test-group]')].every(row => row.hidden);
  };
  buttons.forEach(button => button.addEventListener('click', () => {
    selected = button.dataset.groupFilter;
    buttons.forEach(other => other.setAttribute('aria-pressed', String(other === button)));
    apply();
  }));
  failed.addEventListener('change', apply);
  search.addEventListener('input', apply);
})();

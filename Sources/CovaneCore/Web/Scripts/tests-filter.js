(() => {
  const controls = document.querySelector('.test-filters');
  controls.hidden = false;
  const search = document.querySelector('#test-search');
  const failed = document.querySelector('#failed-only');
  const buttons = [...controls.querySelectorAll('[data-group-filter]')];
  let selected = 'all';
  const ancestorNames = element => {
    const names = [];
    for (let pkg = element.parentElement?.closest('.package'); pkg; pkg = pkg.parentElement?.closest('.package')) {
      names.push(pkg.querySelector(':scope > summary').textContent);
    }
    return names.join(' ');
  };
  const apply = () => {
    const query = search.value.trim().toLocaleLowerCase();
    const failuresOnly = failed.checked;
    document.querySelectorAll('[data-test-group]').forEach(section => {
      const groupMatches = selected === 'all' || section.dataset.testGroup === selected;
      if (section.classList.contains('test-group')) {
        section.querySelectorAll('.suite').forEach(suite => {
          const prefix = ancestorNames(suite) + ' ' + suite.querySelector(':scope > summary').textContent;
          const cases = [...suite.querySelectorAll(':scope > ul > li')];
          cases.forEach(row => {
            row.hidden = (failuresOnly && !row.classList.contains('failed')) ||
              !(prefix + ' ' + row.textContent).toLocaleLowerCase().includes(query);
          });
          suite.hidden = cases.every(row => row.hidden);
          if (query || failuresOnly) suite.open = !suite.hidden;
        });
        section.querySelectorAll('.package').forEach(pkg => {
          const pkgPrefix = ancestorNames(pkg) + ' ' + pkg.querySelector(':scope > summary').textContent;
          const directCases = [...pkg.querySelectorAll(':scope > ul > li')];
          directCases.forEach(row => {
            row.hidden = (failuresOnly && !row.classList.contains('failed')) ||
              !(pkgPrefix + ' ' + row.textContent).toLocaleLowerCase().includes(query);
          });
          const suites = [...pkg.querySelectorAll('.suite')];
          pkg.hidden = directCases.every(row => row.hidden) && suites.every(suite => suite.hidden);
          if (query || failuresOnly) pkg.open = !pkg.hidden;
        });
        const entries = [...section.querySelectorAll(':scope > .package, :scope > .suite')];
        section.hidden = !groupMatches || entries.every(entry => entry.hidden);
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

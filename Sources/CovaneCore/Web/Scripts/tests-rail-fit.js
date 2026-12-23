(() => {
  const rail = document.querySelector('.test-cards.rail');
  // The list of slowest tests is as tall as its names are long, so only a measurement
  // says whether the whole rail can stay in view.
  if (!rail || !rail.querySelector('.slowest')) return;
  const stickyTop = 24;
  const fit = () => rail.classList.toggle('outgrows-window', rail.offsetHeight + stickyTop > innerHeight);
  new ResizeObserver(fit).observe(rail);
  addEventListener('resize', fit);
})();

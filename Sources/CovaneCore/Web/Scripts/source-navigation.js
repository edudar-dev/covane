(() => {
  // Where a row lands below the top of the window: the stylesheet's token, in pixels.
  const topMargin = parseFloat(
    getComputedStyle(document.documentElement).getPropertyValue("--source-top-margin"));
  // Rows within this many pixels of the landing spot count as being on it.
  const tolerance = 2;
  const fragmentId = location.hash.slice(1);
  if (fragmentId) document.getElementById(fragmentId)?.scrollIntoView();
  const isMiss = row => row && (row.classList.contains("missed") || row.classList.contains("partly"));
  // A gap is a run of missed or partly covered lines; its first row stands for it.
  const gaps = [...document.querySelectorAll("tr.missed, tr.partly")]
    .filter(row => !isMiss(row.previousElementSibling));
  const count = document.querySelector(".gap-count");
  const buttons = [...document.querySelectorAll("button[data-gap]")];
  const top = row => row.getBoundingClientRect().top;
  // "Next" means below the spot where rows land, so pressing n again moves on
  // instead of finding the same row.
  const find = direction => direction === "next"
    ? gaps.find(row => top(row) > topMargin + tolerance)
    : gaps.findLast(row => top(row) < topMargin - tolerance);
  const jumpTo = row => {
    const focused = document.activeElement;
    location.replace("#" + row.id);
    window.scrollBy(0, top(row) - topMargin);
    update();
    // Fragment navigation resets focus to the body because the target row is not focusable.
    if (
      focused &&
      focused !== document.activeElement &&
      focused !== document.body &&
      focused !== document.documentElement &&
      !focused.disabled
    ) {
      focused.focus?.({ preventScroll: true });
    }
  };
  const update = () => {
    const position = gaps.filter(row => top(row) <= topMargin + tolerance).length;
    if (count && gaps.length > 0) {
      count.textContent = position > 0
        ? `Gap ${position} of ${gaps.length}`
        : `${gaps.length} ${gaps.length === 1 ? "gap" : "gaps"}`;
    }
    for (const button of buttons) button.disabled = !find(button.dataset.gap);
  };
  for (const button of buttons) {
    button.hidden = false;
    button.addEventListener("click", () => {
      const row = find(button.dataset.gap);
      if (row) jumpTo(row);
    });
  }
  document.addEventListener("keydown", event => {
    const key = event.key.toLowerCase();
    if (event.metaKey || event.ctrlKey || event.altKey || (key !== "n" && key !== "p")) return;
    const row = find(key === "n" ? "next" : "previous");
    if (!row) return;
    event.preventDefault();
    jumpTo(row);
  });
  let isUpdateQueued = false;
  window.addEventListener("scroll", () => {
    if (isUpdateQueued) return;
    isUpdateQueued = true;
    requestAnimationFrame(() => { isUpdateQueued = false; update(); });
  }, { passive: true });
  update();
})();

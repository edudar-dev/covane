(() => {
  // Where a row lands below the top of the window: the stylesheet's token, in pixels.
  const topMargin = parseFloat(
    getComputedStyle(document.documentElement).getPropertyValue("--source-top-margin"));
  if (location.hash) document.querySelector(location.hash)?.scrollIntoView();
  const isMiss = row => row && (row.classList.contains("missed") || row.classList.contains("partly"));
  const runs = [...document.querySelectorAll("tr.missed, tr.partly")]
    .filter(row => !isMiss(row.previousElementSibling));
  document.addEventListener("keydown", event => {
    if (event.metaKey || event.ctrlKey || event.altKey || (event.key !== "n" && event.key !== "p")) return;
    // "Next" means below the spot where rows land, so pressing n again moves on
    // instead of finding the same row.
    const spot = topMargin;
    const target = event.key === "n"
      ? runs.find(row => row.getBoundingClientRect().top > spot + 2)
      : runs.findLast(row => row.getBoundingClientRect().top < spot - 2);
    if (!target) return;
    event.preventDefault();
    window.scrollBy(0, target.getBoundingClientRect().top - spot);
    history.replaceState(null, "", "#" + target.id);
  });
})();

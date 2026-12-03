(() => {
  const header = document.querySelector(".page-header");
  const measureHeader = () =>
    document.documentElement.style.setProperty("--header-height", header.offsetHeight + "px");
  measureHeader();
  addEventListener("resize", measureHeader);
  if (location.hash) document.querySelector(location.hash)?.scrollIntoView();
  const isMiss = row => row && (row.classList.contains("missed") || row.classList.contains("partly"));
  const runs = [...document.querySelectorAll("tr.missed, tr.partly")]
    .filter(row => !isMiss(row.previousElementSibling));
  document.addEventListener("keydown", event => {
    if (event.metaKey || event.ctrlKey || event.altKey || (event.key !== "n" && event.key !== "p")) return;
    // Rows land a little below the sticky header, and "next" means below that spot,
    // so pressing n again moves on instead of finding the same row.
    const spot = header.getBoundingClientRect().bottom + 24;
    const target = event.key === "n"
      ? runs.find(row => row.getBoundingClientRect().top > spot + 2)
      : runs.findLast(row => row.getBoundingClientRect().top < spot - 2);
    if (!target) return;
    event.preventDefault();
    window.scrollBy(0, target.getBoundingClientRect().top - spot);
    history.replaceState(null, "", "#" + target.id);
  });
})();

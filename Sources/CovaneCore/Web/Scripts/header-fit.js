// Keeps the name and tabs on one line: the subtitle gives way first, then a long
// name wraps between its words, and only then do icons replace the tab words.
// Measured here because it depends on the project's name and on which tabs there are.
(() => {
  const header = document.querySelector(".page-header");
  const title = header.querySelector(".site-title");
  const overflows = () =>
    header.scrollWidth > header.clientWidth || title.scrollWidth > title.clientWidth;
  const fit = () => {
    for (const level of ["full", "compact", "wrapped", "icons"]) {
      header.dataset.fit = level;
      if (!overflows()) break;
    }
  };
  addEventListener("resize", fit);
  addEventListener("pageshow", fit);
  fit();
})();

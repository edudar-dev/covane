(() => {
  const list = document.querySelector(".modules");
  const buttons = [...document.querySelectorAll("button[data-sort]")];
  const filter = document.getElementById("filter");
  const status = document.getElementById("file-filter-status");
  document.querySelectorAll("[data-needs-script]").forEach(element => element.hidden = false);
  let key = "name";
  let ascending = true;
  const value = row => key === "name" ? row.dataset.name.toLowerCase() : parseFloat(row.dataset[key]);
  const order = (a, b) => {
    if (key === "name") {
      const foldersFirst = Number(b.matches("details.module")) - Number(a.matches("details.module"));
      if (foldersFirst !== 0) return foldersFirst;
    }
    const [x, y] = [value(a), value(b)];
    // Rows without the value go last, whichever way the rest are sorted.
    if (Number.isNaN(x) || Number.isNaN(y)) return Number.isNaN(x) - Number.isNaN(y);
    return (x < y ? -1 : x > y ? 1 : 0) * (ascending ? 1 : -1);
  };
  const sortContainer = container => {
    const children = [...container.children].filter(child => !child.matches("summary"));
    for (const child of children.sort(order)) {
      if (child.matches("details.module")) {
        sortContainer(child);
      }
      container.append(child);
    }
  };
  const sort = () => {
    sortContainer(list);
    for (const button of buttons) {
      button.dataset.direction = button.dataset.sort === key ? (ascending ? "ascending" : "descending") : "";
    }
  };
  for (const button of buttons) {
    button.addEventListener("click", () => {
      ascending = button.dataset.sort === key ? !ascending : button.dataset.first === "ascending";
      key = button.dataset.sort;
      sort();
    });
  }
  const folders = [...list.querySelectorAll("details.module")];
  // Both the directory URL and its index.html identify the same report.
  const expansionKey = "covane.expanded:" + location.pathname.replace(/[^/]*$/, "");
  const expandedPaths = () => new Set(folders.filter(folder => folder.open).map(folder => folder.dataset.folderPath));
  let manualExpansion = expandedPaths();
  const restoreExpansion = () => {
    for (const folder of folders) folder.open = manualExpansion.has(folder.dataset.folderPath);
  };
  try {
    const saved = JSON.parse(localStorage.getItem(expansionKey));
    if (Array.isArray(saved) && saved.every(path => typeof path === "string")) {
      manualExpansion = new Set(saved);
      restoreExpansion();
    }
  } catch {} // Storage may be blocked or malformed; retain the HTML defaults.
  let searching = false;
  const rememberExpansion = () => {
    if (searching) return;
    manualExpansion = expandedPaths();
    try { localStorage.setItem(expansionKey, JSON.stringify([...manualExpansion])); } catch {}
  };
  for (const folder of folders) folder.addEventListener("toggle", rememberExpansion);
  // A navigation can happen before the asynchronously dispatched toggle event.
  window.addEventListener("pagehide", rememberExpansion);
  const filterContainer = (container, prefix, query) => {
    let hasMatch = false;
    for (const child of container.children) {
      if (child.matches("summary")) continue;
      const name = child.dataset.name;
      const path = prefix ? prefix + "/" + name : name;
      if (child.matches("details.module")) {
        const childMatches = filterContainer(child, path, query);
        child.hidden = !childMatches;
        if (query !== "") child.open = childMatches;
        hasMatch = hasMatch || childMatches;
      } else {
        child.hidden = query !== "" && !path.toLowerCase().includes(query);
        hasMatch = hasMatch || !child.hidden;
      }
    }
    return hasMatch;
  };
  filter.addEventListener("input", () => {
    const query = filter.value.trim().toLowerCase();
    if (!searching) rememberExpansion();
    searching = query !== "";
    const hasMatch = filterContainer(list, "", query);
    if (!searching) restoreExpansion();
    const message = query !== "" && !hasMatch ? "No matching files" : "";
    if (status.textContent !== message) status.textContent = message;
  });
  const shareColumns = { overall: "percent", missed: "percent", change: "percent", regionMissed: "regionPercent", regionChange: "regionPercent" };
  const fallbackIfHidden = () => {
    const active = buttons.find(button => button.dataset.sort === key);
    if (key in shareColumns && getComputedStyle(active).display === "none") {
      key = shareColumns[key];
      ascending = true;
      sort();
    }
  };
  window.addEventListener("resize", fallbackIfHidden);
  const compact = document.getElementById("compact");
  if (compact) {
    const storageKey = "covane.compact";
    // Browsers may refuse storage; the view then just starts out normal.
    try { compact.checked = localStorage.getItem(storageKey) === "true"; } catch {}
    const apply = () => {
      document.body.classList.toggle("compact", compact.checked);
      // Never leave the rows ordered by a column the compact view hides.
      fallbackIfHidden();
    };
    compact.addEventListener("change", () => {
      try { localStorage.setItem(storageKey, compact.checked); } catch {}
      apply();
    });
    apply();
  }
  sort();
})();

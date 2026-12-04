(() => {
  const list = document.querySelector(".modules");
  const items = [...list.children];
  const buttons = [...document.querySelectorAll("button[data-sort]")];
  const filter = document.getElementById("filter");
  document.querySelectorAll("[data-needs-script]").forEach(element => element.hidden = false);
  let key = "name";
  let ascending = true;
  const value = row => key === "name" ? row.dataset.name.toLowerCase() : parseFloat(row.dataset[key]);
  const order = (a, b) => {
    const [x, y] = [value(a), value(b)];
    // Rows without the value go last, whichever way the rest are sorted.
    if (Number.isNaN(x) || Number.isNaN(y)) return Number.isNaN(x) - Number.isNaN(y);
    return (x < y ? -1 : x > y ? 1 : 0) * (ascending ? 1 : -1);
  };
  const sort = () => {
    for (const item of items.sort(order)) {
      if (item.matches("details.module")) {
        item.append(...[...item.querySelectorAll("a.file")].sort(order));
      }
      list.append(item);
    }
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
  filter.addEventListener("input", () => {
    const query = filter.value.trim().toLowerCase();
    for (const item of items) {
      if (item.matches("details.module")) {
        let hasMatch = false;
        for (const file of item.querySelectorAll("a.file")) {
          const path = (item.dataset.name + "/" + file.dataset.name).toLowerCase();
          file.hidden = query !== "" && !path.includes(query);
          hasMatch = hasMatch || !file.hidden;
        }
        item.hidden = !hasMatch;
        item.open = query !== "" && hasMatch;
      } else {
        const path = item.dataset.name.toLowerCase();
        item.hidden = query !== "" && !path.includes(query);
      }
    }
  });
  const compact = document.getElementById("compact");
  if (compact) {
    const storageKey = "covane.compact";
    // Browsers may refuse storage; the view then just starts out normal.
    try { compact.checked = localStorage.getItem(storageKey) === "true"; } catch {}
    const shareColumns = { missed: "percent", change: "percent", regionMissed: "regionPercent", regionChange: "regionPercent" };
    const apply = () => {
      document.body.classList.toggle("compact", compact.checked);
      // Never leave the rows ordered by a column the compact view hides.
      if (compact.checked && key in shareColumns) {
        key = shareColumns[key];
        ascending = true;
      }
      sort();
    };
    compact.addEventListener("change", () => {
      try { localStorage.setItem(storageKey, compact.checked); } catch {}
      apply();
    });
    apply();
  } else {
    sort();
  }
})();

(() => {
  const plot = document.querySelector(".trend-data");
  const svg = plot.querySelector("svg");
  const positions = plot.dataset.positions.split(" ").map(Number);
  const width = svg.viewBox.baseVal.width;
  const rows = [...document.querySelectorAll(".history tbody tr")].reverse();
  const dots = [...svg.querySelectorAll(".trend-dot")];
  const readout = document.querySelector(".history-readout");
  const pages = document.querySelector(".history-pagination");
  const size = pages.querySelector("[data-page-size]");
  let pageSize = Number(size.value);
  const newer = pages.querySelector('[data-direction="newer"]');
  const older = pages.querySelector('[data-direction="older"]');
  const cross = document.createElement("span");
  cross.className = "trend-cross";
  plot.append(cross);
  let selected = -1;
  let offset = -1;

  const showPage = index => {
    const next = Math.floor((rows.length - 1 - index) / pageSize) * pageSize;
    if (next === offset) return;
    offset = next;
    const end = Math.min(offset + pageSize, rows.length);
    rows.forEach((row, i) => {
      const rank = rows.length - 1 - i;
      row.hidden = rank < offset || rank >= end;
    });
    pages.querySelector("span").textContent = `${offset + 1}–${end} of ${rows.length}`;
    newer.disabled = offset === 0;
    older.disabled = end === rows.length;
  };
  // Grid-stacked views keep the table stationary as selections of different heights change.
  const readouts = rows.map(row => {
    const commit = row.querySelector(".commit a");
    const text = row.querySelector(".subject").firstChild;
    const subject = text?.nodeType === Node.TEXT_NODE ? text.textContent : "";
    const values = [...row.querySelectorAll(".lines, .regions, .branches, .conditions")]
      .map(cell => {
        const heading = row.closest("table").tHead.rows[0].cells[cell.cellIndex].textContent;
        const reason = cell.querySelector(".unavailable");
        return reason ? `No coverage data · ${reason.textContent}` :
          `${heading} ${cell.querySelector(".percent")?.textContent ?? "—"}`;
      });
    const link = commit.cloneNode(true);
    const message = document.createElement("span");
    message.textContent = subject;
    message.className = "history-subject";
    const metrics = values.map(value => {
      const span = document.createElement("span");
      span.textContent = value;
      return span;
    });
    const view = document.createElement("div");
    view.className = "history-run-readout";
    view.replaceChildren(link, message, ...metrics);
    return { view, label: [commit.textContent, subject, ...values].join(" · ") };
  });
  readout.replaceChildren(...readouts.map(entry => entry.view));
  const select = index => {
    index = Math.max(0, Math.min(index, rows.length - 1));
    if (index === selected) return;
    selected = index;
    showPage(selected);
    const row = rows[selected];
    rows.forEach(candidate => candidate.classList.toggle("match", candidate === row));
    const x = positions[selected];
    cross.style.left = `${x / width * 100}%`;
    dots.forEach(dot => dot.classList.toggle("match", Number(dot.dataset.x) === x));
    readouts.forEach((entry, i) => entry.view.classList.toggle("match", i === selected));
    plot.setAttribute("aria-valuenow", String(selected + 1));
    plot.setAttribute("aria-valuetext", readouts[selected].label);
  };
  const point = event => {
    const rect = svg.getBoundingClientRect();
    const x = (event.clientX - rect.left) / rect.width * width;
    return positions.reduce((best, position, i) =>
      Math.abs(position - x) < Math.abs(positions[best] - x) ? i : best, 0);
  };
  plot.tabIndex = 0;
  plot.setAttribute("role", "slider");
  plot.setAttribute("aria-label", "Coverage history run");
  plot.setAttribute("aria-valuemin", "1");
  plot.setAttribute("aria-valuemax", String(rows.length));
  plot.addEventListener("pointermove", event => {
    if (event.pointerType !== "touch") select(point(event));
  });
  plot.addEventListener("click", event => select(point(event)));
  plot.addEventListener("keydown", event => {
    const keys = { ArrowLeft: selected - 1, ArrowDown: selected - 1,
      ArrowRight: selected + 1, ArrowUp: selected + 1, Home: 0, End: rows.length - 1 };
    if (!Object.hasOwn(keys, event.key)) return;
    event.preventDefault();
    select(keys[event.key]);
  });
  rows.forEach((row, i) => {
    row.addEventListener("pointerenter", () => select(i));
    row.addEventListener("focusin", () => select(i));
  });
  newer.addEventListener("click", () => select(rows.length - 1 - offset + pageSize));
  older.addEventListener("click", () => select(rows.length - 1 - offset - pageSize));
  size.addEventListener("change", () => {
    pageSize = Number(size.value);
    offset = -1;
    showPage(selected);
  });
  readout.hidden = false;
  pages.hidden = false;
  select(rows.length - 1);
})();

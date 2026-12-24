(() => {
  const pageSize = 10;
  // How long, and how still, a pointer must rest on the chart before the table follows it.
  const restDelayMs = 200;
  const restTolerancePx = 4;
  const plot = document.querySelector(".trend-data");
  const svg = plot.querySelector("svg");
  const positions = plot.dataset.positions.split(" ").map(Number);
  const width = svg.viewBox.baseVal.width;
  const rows = [...document.querySelectorAll(".history tbody tr")].reverse();
  const dots = [...svg.querySelectorAll(".trend-dot")];
  const readout = document.querySelector(".history-readout");
  const pages = document.querySelector(".history-pagination");
  const newer = pages.querySelector('[data-direction="newer"]');
  const older = pages.querySelector('[data-direction="older"]');
  const cross = document.createElement("span");
  cross.className = "trend-cross";
  plot.append(cross);
  const band = document.createElement("span");
  band.className = "trend-band";
  plot.prepend(band);
  let selected = -1; // the run the table follows
  let shown = -1; // the run the crosshair and readout name
  let offset = -1;
  let engaged = false;
  let rest = null;

  // The band reaches halfway to the neighbouring runs, so the page's dots sit inside it.
  const coverRuns = (first, last) => {
    const from = first === 0 ? 0 : (positions[first - 1] + positions[first]) / 2;
    const to = last === positions.length - 1 ? width :
      (positions[last] + positions[last + 1]) / 2;
    band.style.left = `${from / width * 100}%`;
    band.style.width = `${(to - from) / width * 100}%`;
  };
  const showPage = index => {
    const next = Math.floor((rows.length - 1 - index) / pageSize) * pageSize;
    if (next === offset) return;
    offset = next;
    const end = Math.min(offset + pageSize, rows.length);
    rows.forEach((row, i) => {
      const rank = rows.length - 1 - i;
      row.hidden = rank < offset || rank >= end;
    });
    coverRuns(rows.length - end, rows.length - 1 - offset);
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
        const reason = cell.matches(".lines") && row.querySelector(".unavailable");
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
  const show = index => {
    if (index === shown) return;
    shown = index;
    const x = positions[shown];
    cross.style.left = `${x / width * 100}%`;
    dots.forEach(dot => dot.classList.toggle("match", Number(dot.dataset.x) === x));
    readouts.forEach((entry, i) => entry.view.classList.toggle("match", i === shown));
    plot.setAttribute("aria-valuenow", String(shown + 1));
    plot.setAttribute("aria-valuetext", readouts[shown].label);
  };
  const cancelRest = () => {
    if (rest) clearTimeout(rest.timer);
    rest = null;
  };
  const select = index => {
    index = Math.max(0, Math.min(index, rows.length - 1));
    cancelRest();
    show(index);
    if (index === selected) return;
    selected = index;
    showPage(selected);
    const row = rows[selected];
    rows.forEach(candidate => candidate.classList.toggle("match", candidate === row));
  };
  const engage = index => {
    engaged = true;
    select(index);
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
  // A pointer crossing the chart, say towards a commit link, must not turn the table's page.
  const hover = event => {
    const index = point(event);
    if (engaged) return select(index);
    show(index);
    const { clientX: x, clientY: y } = event;
    if (rest && Math.hypot(x - rest.x, y - rest.y) <= restTolerancePx) return;
    cancelRest();
    rest = { x, y, timer: setTimeout(() => engage(shown), restDelayMs) };
  };
  plot.addEventListener("pointerenter", () => { engaged = false; });
  plot.addEventListener("pointermove", event => {
    if (event.pointerType !== "touch") hover(event);
  });
  plot.addEventListener("pointerleave", () => {
    cancelRest();
    show(selected);
  });
  plot.addEventListener("click", event => engage(point(event)));
  plot.addEventListener("keydown", event => {
    const keys = { ArrowLeft: shown - 1, ArrowDown: shown - 1,
      ArrowRight: shown + 1, ArrowUp: shown + 1, Home: 0, End: rows.length - 1 };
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
  readout.hidden = false;
  // With every run on one page there is nothing to page through or to mark.
  band.hidden = pages.hidden = rows.length <= pageSize;
  select(rows.length - 1);
})();

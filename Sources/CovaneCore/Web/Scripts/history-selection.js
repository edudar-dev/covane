(() => {
  // The fewest runs a table page holds, however short the window.
  const minPageSize = 10;
  // How long, and how still, a pointer must rest on the chart before the table follows it.
  const restDelayMs = 200;
  const restTolerancePx = 4;
  // Active commit-rail etching heights extending downward from the rail band's top edge.
  const selectedTickHeight = 8;
  const hoverTickHeight = 7;
  const svgNS = "http://www.w3.org/2000/svg";

  const plot = document.querySelector(".trend-data");
  const svg = plot.querySelector("svg");
  const positions = plot.dataset.positions.split(" ").map(Number);
  const width = svg.viewBox.baseVal.width;
  const railTop = Number(plot.dataset.railTop || (svg.viewBox.baseVal.height - 10));
  const listed = [...document.querySelectorAll(".history tbody tr")]; // newest first
  const rows = [...listed].reverse(); // oldest first, as charted
  const readout = document.querySelector(".history-readout");
  const pages = document.querySelector(".history-pagination");
  const newer = pages.querySelector('[data-direction="newer"]');
  const older = pages.querySelector('[data-direction="older"]');
  const pointsNode = document.querySelector(".trend-points");
  const seriesPoints = pointsNode ? JSON.parse(pointsNode.textContent) : [];

  const band = document.createElement("span");
  band.className = "trend-band";
  plot.prepend(band);

  const createSvg = (tag, className) => {
    const node = document.createElementNS(svgNS, tag);
    if (className) node.setAttribute("class", className);
    return node;
  };

  // Pre-build one marker slot per series so pointer movement never churns the DOM.
  const buildLayer = (layerSelector, markersSelector, isHover) => {
    const layer = svg.querySelector?.(layerSelector);
    if (!layer) return null;
    const guide = layer.querySelector(".trend-guide");
    const rail = layer.querySelector(".trend-rail-active");
    const container = layer.querySelector(markersSelector);
    const hoverClass = isHover ? " trend-marker-hover" : "";
    const slots = [...seriesPoints].reverse().map(series => {
      const group = createSvg("g");
      group.setAttribute("data-series", series.name);
      const dot = createSvg("path", `trend-${series.name} trend-marker${hoverClass}`);
      const core = createSvg("path", "trend-marker-core");
      core.setAttribute("aria-hidden", "true");
      group.append(dot, core);
      container.append(group);
      return { series, group, dot, core };
    });
    return { layer, guide, rail, slots, tickHeight: isHover ? hoverTickHeight : selectedTickHeight };
  };

  const selectedLayer = buildLayer(".trend-selected-layer", ".trend-selected-markers", false);
  const hoverLayer = buildLayer(".trend-hover-layer", ".trend-hover-markers", true);

  const setHidden = (node, isHidden) => {
    node.hidden = isHidden;
    node.toggleAttribute?.("hidden", isHidden);
  };

  const renderLayer = (target, index) => {
    if (!target) return;
    if (index < 0 || index >= positions.length) {
      setHidden(target.layer, true);
      return;
    }
    setHidden(target.layer, false);
    const x = positions[index];
    target.guide.setAttribute("x1", String(x));
    target.guide.setAttribute("x2", String(x));
    target.rail.setAttribute("x1", String(x));
    target.rail.setAttribute("x2", String(x));
    target.rail.setAttribute("y1", String(railTop));
    target.rail.setAttribute("y2", String(railTop + target.tickHeight));
    for (const { series, group, dot, core } of target.slots) {
      const y = series.ys[index];
      if (y == null) {
        setHidden(group, true);
        continue;
      }
      setHidden(group, false);
      const isMeasured = Boolean(series.measured[index]);
      const d = `M${x},${y}h0`;
      dot.setAttribute("d", d);
      dot.classList.toggle("trend-marker-gap", !isMeasured);
      core.setAttribute("d", d);
      setHidden(core, isMeasured);
    }
  };

  let selected = -1; // the run the table follows
  let shown = -1; // the run the readout and hover layer name
  let starts = [0]; // each table page's first place in the list
  let page = -1; // the table page shown
  let engaged = false;
  // Set by a flag, whose scroll can slide another row under a pointer that has not moved.
  let pinned = false;
  let rest = null;

  // The band reaches halfway to the neighbouring runs, so the page's columns sit inside it.
  const coverRuns = (first, last) => {
    const from = first === 0 ? 0 : (positions[first - 1] + positions[first]) / 2;
    const to = last === positions.length - 1 ? width :
      (positions[last] + positions[last + 1]) / 2;
    band.style.left = `${from / width * 100}%`;
    band.style.width = `${(to - from) / width * 100}%`;
  };
  const showPage = index => {
    const next = starts.filter(start => start <= rows.length - 1 - index).length - 1;
    if (next === page) return;
    page = next;
    const offset = starts[page];
    const end = starts[page + 1] ?? rows.length;
    listed.forEach((row, place) => { row.hidden = place < offset || place >= end; });
    coverRuns(rows.length - end, rows.length - 1 - offset);
    pages.querySelector("span").textContent = `${offset + 1}–${end} of ${rows.length}`;
    newer.disabled = offset === 0;
    older.disabled = end === rows.length;
  };
  // Rows differ in height where they wrap, so each page takes what its own rows leave room for.
  const pageStarts = (heights, room) => {
    const found = [0];
    let taken = 0;
    heights.forEach((height, place) => {
      if (place - found[found.length - 1] >= minPageSize && taken + height > room) {
        found.push(place);
        taken = 0;
      }
      taken += height;
    });
    return found;
  };
  const fitPages = () => {
    listed.forEach(row => { row.hidden = false; });
    const heights = listed.map(row => row.getBoundingClientRect().height);
    const listHeight = heights.reduce((sum, height) => sum + height, 0);
    // What the window leaves for rows once everything else on the page has its space.
    const room = () => document.documentElement.clientHeight -
      (document.body.getBoundingClientRect().height - listHeight);
    pages.hidden = true;
    starts = pageStarts(heights, room());
    if (starts.length > 1) {
      pages.hidden = false; // the paging controls need room too
      starts = pageStarts(heights, room());
    }
    // With every run on one page there is nothing to mark.
    band.hidden = starts.length === 1;
    page = -1;
    showPage(selected);
  };
  // Grid-stacked views keep the table stationary as selections of different heights change.
  const readouts = rows.map(row => {
    const commit = row.querySelector(".commit a");
    const text = row.querySelector(".subject").firstChild;
    const subject = text?.nodeType === Node.TEXT_NODE ? text.textContent : "";
    const unavailable = row.querySelector(".unavailable");
    const values = unavailable
      ? [`No coverage data · ${unavailable.textContent}`]
      : [...row.querySelectorAll(".lines, .regions, .branches, .conditions")]
          .map(cell => {
            const heading = row.closest("table").tHead.rows[0].cells[cell.cellIndex].textContent;
            return `${heading} ${cell.querySelector(".percent")?.textContent ?? "—"}`;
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
    renderLayer(hoverLayer, shown === selected ? -1 : shown);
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
    if (index !== selected) {
      selected = index;
      renderLayer(selectedLayer, selected);
      showPage(selected);
      const row = rows[selected];
      rows.forEach(candidate => candidate.classList.toggle("match", candidate === row));
    }
    show(selected);
    renderLayer(hoverLayer, -1);
  };
  const engage = index => {
    engaged = true;
    select(index);
  };
  const point = event => {
    if (positions.length <= 1) return 0;
    const rect = svg.getBoundingClientRect();
    if (!rect.width) return 0;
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
    row.addEventListener("pointerenter", event => {
      if (!pinned || event.pointerType === "touch") select(i);
    });
    row.addEventListener("focusin", () => select(i));
    row.addEventListener("run-select", () => { // from the run's chart flag
      pinned = true;
      select(i);
    });
  });
  addEventListener("pointermove", () => { pinned = false; });
  newer.addEventListener("click", () => select(rows.length - 1 - starts[page - 1]));
  older.addEventListener("click", () => select(rows.length - 1 - starts[page + 1]));
  readout.hidden = false;
  select(rows.length - 1);
  fitPages();
  addEventListener("resize", fitPages);
  // Also once every script has run, and on a return from the back/forward cache.
  addEventListener("pageshow", fitPages);
})();

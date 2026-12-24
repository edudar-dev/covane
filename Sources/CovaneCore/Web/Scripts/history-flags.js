// Flags above the chart each run that moved line coverage, as the table's change says.
// Scripted because whether two flags collide depends on the chart's width. It runs before
// history-selection.js, which measures the room the flags leave for the table.
(() => {
  // The smallest change in line coverage, in percentage points, that is flagged.
  const flaggedPoints = 1;
  const gapPx = 2;
  const plot = document.querySelector(".trend-data");
  const svg = plot.querySelector("svg");
  const positions = plot.dataset.positions.split(" ").map(Number);
  const rows = [...document.querySelectorAll(".history tbody tr")].reverse(); // oldest first
  const flags = rows.flatMap((row, run) => {
    // The table words the change from the previous run with coverage, signed.
    const change = row.querySelector(".lines .change");
    if (!(Math.abs(Number(change?.textContent)) >= flaggedPoints)) return [];
    const rose = change.textContent.startsWith("+");
    const amount = change.textContent.slice(1);
    const commit = row.querySelector(".commit a").textContent;
    const message = row.querySelector(".subject").textContent;
    const button = document.createElement("button");
    button.type = "button";
    // The table's own classes, so the colours are the same ones.
    button.className = `${change.className} trend-flag`;
    button.textContent = `${rose ? "▲" : "▼"}${amount}`;
    button.title = message || commit;
    const moved = `Line coverage ${rose ? "up" : "down"} ${amount} points, ${commit}`;
    button.setAttribute("aria-label", message ? `${moved}: ${message}` : moved);
    button.addEventListener("click", () => {
      row.dispatchEvent(new Event("run-select"));
      row.scrollIntoView({ block: "nearest" });
    });
    return [{ button, position: positions[run] }];
  });
  if (flags.length === 0) return;
  const strip = document.createElement("div");
  strip.className = "trend-flags";
  strip.append(...flags.map(flag => flag.button));
  document.querySelector(".trend-plot").prepend(strip);
  const layOut = () => {
    const scale = svg.getBoundingClientRect().width / svg.viewBox.baseVal.width;
    const pitch = flags[0].button.offsetHeight + gapPx;
    const ends = []; // each row's right edge, the row beside the chart first
    for (const { button, position } of flags) {
      const width = button.offsetWidth;
      const left = Math.max(0,
        Math.min(position * scale - width / 2, strip.clientWidth - width));
      // As many rows as it takes: a flag is never left out or laid over another.
      let row = ends.findIndex(end => left >= end + gapPx);
      if (row < 0) row = ends.length;
      ends[row] = left + width;
      button.style.left = `${left}px`;
      button.style.bottom = `${row * pitch}px`;
    }
    strip.style.height = `${ends.length * pitch - gapPx}px`;
  };
  layOut();
  addEventListener("resize", layOut);
  addEventListener("pageshow", layOut);
})();

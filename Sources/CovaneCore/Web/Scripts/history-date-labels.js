// Dates the chart under the first run of each day. Scripted because a run's day depends
// on the viewer's time zone, and whether two labels collide on the chart's width.
(() => {
  const labelGapPx = 8;
  const plot = document.querySelector(".trend-data");
  const svg = plot.querySelector("svg");
  const positions = plot.dataset.positions.split(" ").map(Number);
  const format = new Intl.DateTimeFormat(undefined, { month: "short", day: "numeric" });
  const dates = [...document.querySelectorAll(".history tbody time")].reverse()
    .map(time => new Date(time.dateTime));
  const strip = document.createElement("div");
  strip.className = "trend-dates";
  // The table already gives every run's date.
  strip.setAttribute("aria-hidden", "true");
  const labels = dates.flatMap((date, run) => {
    if (run > 0 && date.toDateString() === dates[run - 1].toDateString()) return [];
    const label = document.createElement("span");
    label.textContent = format.format(date);
    return [{ label, position: positions[run] }];
  });
  strip.append(...labels.map(({ label }) => label));
  plot.after(strip);
  const layOut = () => {
    const scale = svg.getBoundingClientRect().width / svg.viewBox.baseVal.width;
    let previousEnd = -Infinity;
    for (const { label, position } of labels) {
      label.hidden = false;
      const width = label.offsetWidth;
      const left = Math.max(0,
        Math.min(position * scale - width / 2, strip.clientWidth - width));
      label.hidden = left < previousEnd + labelGapPx;
      if (label.hidden) continue;
      label.style.left = `${left}px`;
      previousEnd = left + width;
    }
  };
  new ResizeObserver(layOut).observe(strip);
})();

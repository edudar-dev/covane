// One sample per illustrative commit, traced from covane's banner trend curves.
const BANNER_HISTORY = [[20,4],[15,-2],[13,-8],[6,-10],[10,-4],[18,4],[22,10],[18,7],[22,-6],[14,0],[12,2]];

// Keep browser code as source literals because Wrangler rewrites JavaScript functions when bundling.
const animationSource = `/** Return paired commit coordinates in viewport CSS pixels. */
function commitPoints(width, height, history) {
  const margin = 8;
  const interval = 36;
  const span = Math.max(0, width - margin);
  const steps = Math.max(2, Math.round(span / interval));
  const samples = history.flat();
  const highest = Math.max(...samples);
  const valueSpan = Math.max(42, highest - Math.min(...samples));
  const y = value => height - margin - (highest - value) * (height - 2 * margin) / valueSpan;
  return Array.from({ length: steps + 1 }, (_, i) => {
    const x = i * span / steps;
    const [line, region] = history[i % history.length];
    return [x, y(line), y(region)];
  });
}

// Each animation uses the document timeline, so resizing never restarts the sweep.
function animateCoverage(history) {
  const motion = matchMedia("(prefers-reduced-motion: no-preference)");
  const charts = [...document.querySelectorAll(".tracks")];
  const eyes = document.querySelector(".pupil");
  const sweep = .5;
  const cycle = { duration: 12000, iterations: Infinity, easing: "linear" };
  const bannerStroke = 1.45;
  const point = (offset, x, y, opacity = 1) => ({
    offset, opacity, transform: \`translate(\${x}px,\${y}px)\`
  });
  function follow(element, frames) {
    const animation = element.animate(frames, cycle);
    animation.startTime = 0;
  }
  function draw(chart) {
    const { left, width, height } = chart.getBoundingClientRect();
    const viewport = document.documentElement.clientWidth;
    const radius = viewport < 700 ? 2 : 2.35;
    const stroke = bannerStroke;
    const commits = commitPoints(width, height, history);
    chart.replaceChildren();
    for (const [series, color] of ["lines", "regions"].entries()) {
      const points = commits.map(commit => [commit[0], commit[series + 1]]);
      const group = document.createElementNS("http://www.w3.org/2000/svg", "g");
      group.style.color = \`var(--\${color})\`;
      const glow = \`<polyline fill="none" stroke="currentColor" stroke-width="\${stroke * 3}"
        opacity=".16" points="\${points.join(" ")}"/>\`;
      group.innerHTML = glow + \`<polyline fill="none" stroke="currentColor" stroke-width="\${stroke}"
        points="\${points.join(" ")}"/>\` + points.map(([cx, cy], i) => {
        const terminal = i === points.length - 1;
        const halo = terminal ? \`<circle cx="\${cx}" cy="\${cy}" r="\${radius * 2}"
          fill="currentColor" opacity=".2"/>\` : "";
        return halo + \`<circle cx="\${cx}" cy="\${cy}" r="\${radius}" fill="var(--tile)"
          stroke="currentColor" stroke-width="\${stroke}"/>\`;
      }).join("");
      chart.append(group);
      if (!motion.matches) continue;
      const signal = document.createElementNS("http://www.w3.org/2000/svg", "g");
      signal.style.opacity = "0";
      signal.innerHTML = \`<circle r="\${radius * 2.2}" fill="currentColor" opacity=".32"/>
        <circle r="\${radius * 1.28}" fill="currentColor"/><circle r="\${radius * .73}" fill="white"/>\`;
      group.append(signal);
      const offset = x => Math.max(0, Math.min(sweep, sweep * (left + x) / viewport));
      const first = points[0], last = points.at(-1);
      const frames = [point(offset(0), 0, first[1], 0),
        ...points.map(([x, y]) => point(offset(x), x, y)),
        point(offset(width), width, last[1], 0), point(1, width, last[1], 0)];
      follow(signal, frames);
    }
  }
  function trackWithEyes(banner) {
    eyes.getAnimations().forEach(animation => animation.cancel());
    if (!motion.matches || !banner) return;
    const viewport = document.documentElement.clientWidth;
    const { left, width } = banner.getBoundingClientRect();
    const owl = document.querySelector(".lookout").getBoundingClientRect();
    const owlCenter = owl.left + owl.width / 2;
    const endOffset = Math.max(0.02, Math.min(sweep, sweep * (left + width) / viewport));
    const endLookX = Math.max(-4, Math.min(3, Math.round(6 * (left + width - owlCenter) / viewport)));
    const returnAt = Math.min(0.95, endOffset + 0.04);
    const restUntil = Math.max(returnAt, 0.96);
    follow(eyes, [
      point(0, -4, 1),
      point(endOffset, endLookX, 2),
      point(returnAt, 0, 0),
      point(restUntil, 0, 0),
      point(1, -4, 1)
    ]);
  }
  function redraw() {
    charts.forEach(draw);
    trackWithEyes(charts[0]);
  }
  new ResizeObserver(redraw).observe(document.querySelector("main"));
  window.addEventListener("resize", redraw);
  motion.addEventListener("change", redraw);
  redraw();
}`;

const STYLES = `
:root { --reach: min(38vw, calc(50vw - min(45.5vw, 37rem) + 212px)); }
header, .row, footer { position: relative; }
.tracks { pointer-events: none; --lines: light-dark(#207c72,#70d9c2); --regions: var(--link); }
@media print { .tracks { display: none; } }
`;

export const circuits = {
  styles: STYLES,
  header: `<svg class="tracks inlet" aria-hidden="true"></svg>`,
  script: `<script>${animationSource}\nanimateCoverage(${JSON.stringify(BANNER_HISTORY)});</script>`
};

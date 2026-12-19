// One sample per illustrative commit, shared by the two coverage measures.
const HISTORIES = [
  [[10,20],[5,16],[12,22],[2,13],[-4,8],[-9,4]],
  [[9,25],[9,28],[5,23],[8,23],[8,26],[5,22]],
  [[6,24],[10,28],[10,28],[5,24],[8,26],[8,23]],
  [[17,39],[12,33],[12,33],[20,37],[11,37],[11,30]]
];

// Keep browser code as source literals because Wrangler rewrites JavaScript functions when bundling.
const animationSource = `/** Return paired commit coordinates in viewport CSS pixels. */
function commitPoints(width, height, history, banner) {
  const margin = 8;
  const interval = 50;
  const start = banner ? 0 : margin;
  const span = Math.max(0, width - start - margin);
  const steps = Math.max(2, Math.round(span / interval));
  return Array.from({ length: steps + 1 }, (_, i) => {
    const x = start + i * span / steps;
    const [line, region] = history[i % history.length];
    const y = value => banner ? height * .52 + value * height / 56 : value;
    return [x, y(line), y(region)];
  });
}

// Each animation uses the document timeline, so resizing never restarts the sweep.
function animateCoverage(histories) {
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
  function draw(chart, index) {
    const { left, width, height } = chart.getBoundingClientRect();
    const viewport = document.documentElement.clientWidth;
    const banner = chart.classList.contains("inlet");
    const side = chart.classList.contains("port");
    const fromLeft = banner || chart.classList.contains("reverse");
    const radius = banner ? (viewport < 700 ? 2 : 2.35) : (side || viewport < 700 ? 2.65 : 4);
    const stroke = banner ? bannerStroke : (side ? 1.65 : 2.7);
    const commits = commitPoints(width, height, histories[index % histories.length], banner);
    chart.replaceChildren();
    for (const [series, color] of ["lines", "regions"].entries()) {
      const points = commits.map(commit => [commit[0], commit[series + 1]]);
      const edge = fromLeft ? 0 : width;
      const [x, y] = fromLeft ? points[0] : points.at(-1);
      const group = document.createElementNS("http://www.w3.org/2000/svg", "g");
      group.style.color = \`var(--\${color})\`;
      const glow = banner ? \`<polyline fill="none" stroke="currentColor" stroke-width="\${stroke * 3}"
        opacity=".16" points="\${points.join(" ")}"/>\` : "";
      const stub = banner ? "" : \`<path stroke="currentColor" stroke-width="\${stroke}"
        d="M\${x} \${y}H\${edge}"/>\`;
      group.innerHTML = glow + \`<polyline fill="none" stroke="currentColor" stroke-width="\${stroke}"
        points="\${points.join(" ")}"/>\` + stub + points.map(([cx, cy], i) => {
        const terminal = fromLeft ? i === points.length - 1 : i === 0;
        const halo = banner && terminal ? \`<circle cx="\${cx}" cy="\${cy}" r="\${radius * 2}"
          fill="currentColor" opacity=".2"/>\` : "";
        const fill = banner ? "var(--tile)" : (terminal ? "var(--page)" : "currentColor");
        const ring = banner || terminal ? stroke : 0;
        return halo + \`<circle cx="\${cx}" cy="\${cy}" r="\${radius}" fill="\${fill}"
          stroke="currentColor" stroke-width="\${ring}"/>\`;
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
  function trackWithEyes() {
    eyes.getAnimations().forEach(animation => animation.cancel());
    if (!motion.matches) return;
    const owl = document.querySelector(".lookout").getBoundingClientRect();
    const crossing = (owl.left + owl.width / 2) / document.documentElement.clientWidth;
    follow(eyes, [point(0, -4, 1), point(sweep * crossing, 0, 2),
      point(sweep, 3, 1), point(sweep + .04, 0, 0), point(.97, 0, 0), point(1, -4, 1)]);
  }
  function redraw() {
    charts.forEach(draw);
    trackWithEyes();
  }
  new ResizeObserver(redraw).observe(document.querySelector("main"));
  window.addEventListener("resize", redraw);
  motion.addEventListener("change", redraw);
  redraw();
}`;

const chart = placement => `<svg class="tracks ${placement}" aria-hidden="true"></svg>`;

const STYLES = `
:root { --reach: min(38vw, calc(50vw - min(45.5vw, 37rem) + 212px)); }
header, .row, footer { position: relative; }
.frame { overflow: clip; }
.tracks { pointer-events: none; --lines: light-dark(#207c72,#70d9c2); --regions: var(--link); }
.port, .return { position: absolute; overflow: visible; }
.port { top: -18px; height: 36px; left: calc(100% - 66px); width: calc(50vw - 50% + 66px); background: var(--page); }
.reverse { left: auto; right: calc(100% - 66px); }
.return { top: 10px; height: 54px; right: calc(50% - 50vw); width: var(--reach); }
@media (max-width: 47rem) {
  footer { padding-bottom: 4rem; }
  .return { top: auto; bottom: 5px; }
}
@media print { .tracks { display: none; } }
`;

export const circuits = {
  styles: STYLES,
  header: chart("inlet"),
  footer: chart("return"),
  divider(position) { return chart(position % 2 ? "port" : "port reverse"); },
  script: `<script>${animationSource}\nanimateCoverage(${JSON.stringify(HISTORIES)});</script>`
};

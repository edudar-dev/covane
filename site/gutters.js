// Wide-screen side gutters: unique faded source-code minimaps, 45°/90° anchored connectors,
// and staggered signal pulses synchronized to the document timeline.

// Each minimap block is unique: [indentPx, widthPx, state] where state is 0 (code),
// 1 (covered), or 2 (missed/partial). Clusters anchor vertically to `.row` bounds.
const LEFT_CLUSTERS = [
  { row: 0, yFrac: 0.14, depth: 0.28, lines: [
    [0, 34, 0], [6, 48, 0], [12, 30, 0], [12, 54, 1], [12, 26, 0], [6, 18, 0],
    [0, 0, 0], [0, 42, 0], [6, 52, 0], [12, 36, 0], [12, 46, 2], [6, 24, 0], [0, 14, 0]
  ] },
  { row: 0, yFrac: 0.66, depth: 0.52, lines: [
    [0, 28, 0], [6, 44, 0], [6, 56, 1], [12, 38, 0], [12, 22, 0], [6, 40, 0],
    [0, 12, 0], [0, 0, 0], [0, 36, 0], [6, 48, 0], [6, 30, 0], [0, 16, 0]
  ] },
  { row: 1, yFrac: 0.24, depth: 0.34, lines: [
    [0, 40, 0], [6, 32, 0], [12, 50, 0], [12, 42, 1], [18, 28, 0], [12, 34, 0],
    [6, 20, 0], [0, 0, 0], [0, 34, 0], [6, 54, 2], [12, 30, 0], [6, 22, 0], [0, 10, 0]
  ] },
  { row: 2, yFrac: 0.32, depth: 0.44, lines: [
    [0, 30, 0], [6, 46, 0], [12, 38, 1], [12, 24, 0], [6, 42, 0], [0, 18, 0],
    [0, 0, 0], [0, 36, 0], [6, 28, 0], [6, 44, 0], [0, 14, 0]
  ] }
];

const RIGHT_CLUSTERS = [
  { row: 0, yFrac: 0.20, depth: 0.32, lines: [
    [0, 38, 0], [6, 50, 0], [12, 32, 1], [12, 44, 0], [6, 26, 0], [0, 14, 0],
    [0, 0, 0], [0, 46, 0], [6, 34, 0], [12, 52, 2], [12, 24, 0], [6, 18, 0]
  ] },
  { row: 0, yFrac: 0.72, depth: 0.50, lines: [
    [0, 26, 0], [6, 42, 0], [6, 36, 0], [12, 48, 1], [12, 30, 0], [6, 20, 0],
    [0, 0, 0], [0, 32, 0], [6, 44, 0], [12, 28, 0], [0, 12, 0]
  ] },
  { row: 1, yFrac: 0.34, depth: 0.26, lines: [
    [0, 44, 0], [6, 30, 0], [12, 54, 1], [18, 32, 0], [12, 26, 0], [6, 38, 0],
    [0, 16, 0], [0, 0, 0], [0, 36, 0], [6, 48, 2], [12, 34, 0], [6, 22, 0], [0, 12, 0]
  ] },
  { row: 2, yFrac: 0.28, depth: 0.46, lines: [
    [0, 34, 0], [6, 48, 0], [12, 30, 0], [12, 42, 1], [6, 26, 0], [0, 16, 0],
    [0, 0, 0], [0, 40, 0], [6, 32, 0], [6, 22, 0], [0, 12, 0]
  ] }
];

// Keep browser code as source literals because Wrangler rewrites JavaScript functions when bundling.
const gutterSource = `function renderGutters(leftClusters, rightClusters) {
  const ns = "http://www.w3.org/2000/svg";
  const motion = matchMedia("(prefers-reduced-motion: no-preference)");
  const frame = document.querySelector(".frame");
  const leftSvg = document.querySelector(".gutter-left");
  const rightSvg = document.querySelector(".gutter-right");
  if (!frame || !leftSvg || !rightSvg) return;

  const linePitch = 5;
  const barHeight = 2.2;
  const blockPad = 6;
  const minGutterWidth = 96;
  const cycle = { duration: 12000, iterations: Infinity, easing: "linear" };
  const travelShare = 0.24;
  const maxPulseOpacity = 0.55;

  function route45(x0, y0, x1, y1) {
    const dx = x1 - x0, dy = y1 - y0;
    const adx = Math.abs(dx), ady = Math.abs(dy);
    if (adx < 0.05 || ady < 0.05) return [[x0, y0], [x1, y1]];
    const sx = Math.sign(dx), sy = Math.sign(dy);
    if (adx >= ady) {
      const lead = Math.min(adx - ady, Math.max(10, (adx - ady) * 0.45));
      const pts = [[x0, y0]];
      if (lead > 0.05) pts.push([x0 + sx * lead, y0]);
      const diagX = x0 + sx * (lead + ady);
      pts.push([diagX, y1]);
      if (Math.abs(x1 - diagX) > 0.05) pts.push([x1, y1]);
      return pts;
    }
    return [[x0, y0], [x1, y0 + sy * adx], [x1, y1]];
  }

  function pulseFrames(points, phase) {
    const segs = [];
    let total = 0;
    for (let i = 1; i < points.length; i++) {
      const len = Math.hypot(points[i][0] - points[i - 1][0], points[i][1] - points[i - 1][1]);
      segs.push(len);
      total += len;
    }
    if (total < 1) return null;
    const start = phase;
    const end = phase + travelShare;
    const frames = [];
    const at = (offset, x, y, opacity) => ({
      offset, opacity, transform: \`translate(\${x.toFixed(1)}px,\${y.toFixed(1)}px)\`
    });
    if (start > 0) frames.push(at(0, points[0][0], points[0][1], 0));
    frames.push(at(start, points[0][0], points[0][1], 0));
    let walked = 0;
    for (let i = 1; i < points.length; i++) {
      walked += segs[i - 1];
      const frac = walked / total;
      const offset = start + frac * travelShare;
      const opacity = i === points.length - 1 ? 0 : maxPulseOpacity;
      frames.push(at(offset, points[i][0], points[i][1], opacity));
    }
    if (end < 1) frames.push(at(1, points.at(-1)[0], points.at(-1)[1], 0));
    return frames;
  }

  function drawSide(svg, clusters, isLeft, rowRects, frameTop, frameHeight) {
    svg.replaceChildren();
    const { width } = svg.getBoundingClientRect();
    if (width < minGutterWidth || !rowRects.length) return;
    svg.setAttribute("viewBox", \`0 0 \${width} \${frameHeight}\`);

    const edgeX = isLeft ? width : 0;
    const outward = isLeft ? -1 : 1;
    const maxBlockWidth = 68;
    const staticParts = [];
    const pulseSpecs = [];

    clusters.forEach((cluster, idx) => {
      const row = rowRects[Math.min(cluster.row, rowRects.length - 1)];
      const blockHeight = cluster.lines.length * linePitch;
      const anchorY = Math.round(row.top - frameTop + row.height * cluster.yFrac);
      const blockY = Math.max(24, Math.min(frameHeight - blockHeight - 24,
        anchorY - Math.round(blockHeight * 0.42)));
      const inset = Math.round(Math.max(36, Math.min(width - maxBlockWidth - 16, width * cluster.depth)));
      const blockX = isLeft ? Math.max(12, width - inset - maxBlockWidth) : inset;

      const targets = [];
      cluster.lines.forEach(([indent, w, state], lineIndex) => {
        if (!w) return;
        const y = blockY + lineIndex * linePitch;
        const x = blockX + indent;
        const fill = state === 1 ? "var(--cov-hit)" : state === 2 ? "var(--cov-miss)" : "var(--code-bar)";
        staticParts.push(\`<rect x="\${x}" y="\${y}" width="\${w}" height="\${barHeight}" rx="1" fill="\${fill}"/>\`);
        if (state) {
          const tipX = isLeft ? x + w + blockPad : x - blockPad;
          targets.push({ x: tipX, y: y + barHeight / 2, state });
        }
      });

      if (!targets.length) return;
      const primary = targets[0];
      const forkDist = Math.round(Math.max(18, Math.min(Math.abs(primary.x - edgeX) * 0.45, 56)));
      const forkX = edgeX + outward * forkDist;
      const primaryPts = route45(edgeX, anchorY, primary.x, primary.y);

      if (targets.length === 1) {
        staticParts.push(\`<polyline fill="none" stroke="var(--wire)" stroke-width="1" points="\${primaryPts.map(p => p.join(",")).join(" ")}"/>\`);
        staticParts.push(\`<circle cx="\${edgeX}" cy="\${anchorY}" r="2.1" fill="var(--page)" stroke="var(--wire-node)" stroke-width="1.1"/>\`);
        staticParts.push(\`<circle cx="\${primary.x}" cy="\${primary.y}" r="2" fill="\${primary.state === 1 ? "var(--cov-hit)" : "var(--cov-miss)"}"/>\`);
        pulseSpecs.push({ points: primaryPts, state: primary.state });
      } else {
        const trunkPts = [[edgeX, anchorY], [forkX, anchorY]];
        const branchA = route45(forkX, anchorY, primary.x, primary.y);
        const fullA = [...trunkPts, ...branchA.slice(1)];
        staticParts.push(\`<polyline fill="none" stroke="var(--wire)" stroke-width="1" points="\${fullA.map(p => p.join(",")).join(" ")}"/>\`);
        staticParts.push(\`<circle cx="\${edgeX}" cy="\${anchorY}" r="2.1" fill="var(--page)" stroke="var(--wire-node)" stroke-width="1.1"/>\`);
        staticParts.push(\`<circle cx="\${forkX}" cy="\${anchorY}" r="2.1" fill="var(--page)" stroke="var(--wire-node)" stroke-width="1.1"/>\`);
        staticParts.push(\`<circle cx="\${primary.x}" cy="\${primary.y}" r="2" fill="\${primary.state === 1 ? "var(--cov-hit)" : "var(--cov-miss)"}"/>\`);
        pulseSpecs.push({ points: fullA, state: primary.state });

        for (let t = 1; t < targets.length; t++) {
          const target = targets[t];
          const branch = route45(forkX, anchorY, target.x, target.y);
          staticParts.push(\`<polyline fill="none" stroke="var(--wire)" stroke-width="1" points="\${branch.map(p => p.join(",")).join(" ")}"/>\`);
          staticParts.push(\`<circle cx="\${target.x}" cy="\${target.y}" r="2" fill="\${target.state === 1 ? "var(--cov-hit)" : "var(--cov-miss)"}"/>\`);
          pulseSpecs.push({ points: [...trunkPts, ...branch.slice(1)], state: target.state });
        }
      }
    });

    const layer = document.createElementNS(ns, "g");
    layer.innerHTML = staticParts.join("");
    svg.append(layer);

    if (!motion.matches) return;
    const sideOffset = isLeft ? 0 : 0.37;
    pulseSpecs.forEach((spec, idx) => {
      const phase = (sideOffset + idx * 0.19) % (1 - travelShare);
      const frames = pulseFrames(spec.points, phase);
      if (!frames) return;
      const pulse = document.createElementNS(ns, "g");
      pulse.style.color = spec.state === 1 ? "var(--pulse-hit)" : "var(--pulse-miss)";
      pulse.style.opacity = "0";
      pulse.innerHTML = '<circle r="4" fill="currentColor" opacity=".22"/><circle r="1.5" fill="currentColor"/>';
      svg.append(pulse);
      const anim = pulse.animate(frames, cycle);
      anim.startTime = 0;
    });
  }

  function redraw() {
    const frameRect = frame.getBoundingClientRect();
    const rowRects = [...document.querySelectorAll(".row")].map(el => el.getBoundingClientRect());
    drawSide(leftSvg, leftClusters, true, rowRects, frameRect.top, frameRect.height);
    drawSide(rightSvg, rightClusters, false, rowRects, frameRect.top, frameRect.height);
  }

  new ResizeObserver(redraw).observe(frame);
  window.addEventListener("resize", redraw);
  motion.addEventListener("change", redraw);
  redraw();
}`;

const STYLES = `
.frame { position: relative; overflow: clip; }
.gutters {
  position: absolute; inset: 0; pointer-events: none; overflow: hidden;
  --wire: light-dark(oklch(55% 0.045 var(--hue) / 0.24), oklch(70% 0.06 var(--hue) / 0.26));
  --wire-node: light-dark(oklch(48% 0.06 var(--hue) / 0.42), oklch(74% 0.075 var(--hue) / 0.46));
  --code-bar: light-dark(oklch(42% 0.02 var(--hue) / 0.14), oklch(78% 0.025 var(--hue) / 0.14));
  --cov-hit: light-dark(oklch(54% 0.12 168 / 0.55), oklch(76% 0.11 172 / 0.58));
  --cov-miss: light-dark(oklch(58% 0.14 45 / 0.58), oklch(72% 0.14 45 / 0.62));
  --pulse-hit: light-dark(#1d8a7a, #72dfcb);
  --pulse-miss: light-dark(#c66a2b, #e89b62);
}
.gutter-art {
  position: absolute; top: 0; bottom: 0; height: 100%;
  width: calc(50% - min(45.5%, 37rem)); overflow: visible;
}
.gutter-left {
  left: 0;
  mask-image: linear-gradient(to right, transparent 0%, transparent 12%, black 52%, black 100%);
}
.gutter-right {
  right: 0;
  mask-image: linear-gradient(to left, transparent 0%, transparent 12%, black 52%, black 100%);
}
@media (max-width: 86rem) { .gutters { display: none; } }
@media print { .gutters { display: none; } }
`;

export const gutters = {
  styles: STYLES,
  markup: `<div class="gutters" aria-hidden="true"><svg class="gutter-art gutter-left"></svg><svg class="gutter-art gutter-right"></svg></div>`,
  script: `<script>${gutterSource}\nrenderGutters(${JSON.stringify(LEFT_CLUSTERS)}, ${JSON.stringify(RIGHT_CLUSTERS)});</script>`
};

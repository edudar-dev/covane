// Wide-screen side gutters: 5-layer composition with ambient wash, 10 depth-tiered
// source-code minimaps, sweeping 0/45/90-degree tiered connectors, knockout glow nodes,
// Rolane horizontal fade mask, and staggered document-timeline pulses.

// 10 unique minimap groups (5 left, 5 right) with depth-tiered opacity:
// inner 0.68-0.72, lower 0.58, outer 0.40-0.46.
const LEFT_MINIMAPS = [
  { id: "L0", row: 0, yFrac: 0.30, depth: 0.38, opacity: 0.46, lines: 28, seed: 11, hits: [6, 20], misses: [14] },
  { id: "L1", row: 0, yFrac: 0.08, depth: 0.08, opacity: 0.72, lines: 30, seed: 23, hits: [7, 21], misses: [15] },
  { id: "L2", row: 0, yFrac: 0.74, depth: 0.10, opacity: 0.68, lines: 32, seed: 37, hits: [9, 24], misses: [16] },
  { id: "L3", row: 1, yFrac: 0.46, depth: 0.40, opacity: 0.44, lines: 28, seed: 53, hits: [8, 20], misses: [14] },
  { id: "L4", row: 2, yFrac: 0.22, depth: 0.18, opacity: 0.58, lines: 30, seed: 71, hits: [6, 22], misses: [13] }
];

const RIGHT_MINIMAPS = [
  { id: "R0", row: 0, yFrac: 0.10, depth: 0.09, opacity: 0.70, lines: 30, seed: 17, hits: [7, 20], misses: [14] },
  { id: "R1", row: 0, yFrac: 0.56, depth: 0.38, opacity: 0.46, lines: 28, seed: 31, hits: [8, 21], misses: [15] },
  { id: "R2", row: 1, yFrac: 0.20, depth: 0.10, opacity: 0.68, lines: 32, seed: 47, hits: [6, 23], misses: [14] },
  { id: "R3", row: 1, yFrac: 0.70, depth: 0.40, opacity: 0.42, lines: 26, seed: 61, hits: [7, 19], misses: [12] },
  { id: "R4", row: 2, yFrac: 0.24, depth: 0.18, opacity: 0.58, lines: 30, seed: 79, hits: [8, 22], misses: [15] }
];

// Keep browser code as source literals because Wrangler rewrites JavaScript functions when bundling.
const gutterSource = `function renderGutters(leftSpecs, rightSpecs) {
  const ns = "http://www.w3.org/2000/svg";
  const motion = matchMedia("(prefers-reduced-motion: no-preference)");
  const frame = document.querySelector(".frame");
  const leftSvg = document.querySelector(".gutter-left");
  const rightSvg = document.querySelector(".gutter-right");
  if (!frame || !leftSvg || !rightSvg) return;

  const linePitch = 3.8;
  const barHeight = 1.6;
  const blockPad = 5;
  const minGutterWidth = 36;
  const cycle = { duration: 12000, iterations: Infinity, easing: "linear" };
  const travelShare = 0.26;
  const maxPulseOpacity = 0.58;

  // Deterministic PRNG for unique, syntax-like multi-token minimap lines per block.
  function makeRng(seed) {
    let s = seed >>> 0;
    return () => {
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      return s / 4294967296;
    };
  }

  // Prefer horizontal -> 45-degree diagonal -> horizontal PCB routing.
  function route45(x0, y0, x1, y1, bias = 0.35) {
    const r = v => Math.round(v * 10) / 10;
    x0 = r(x0); y0 = r(y0); x1 = r(x1); y1 = r(y1);
    const dx = r(x1 - x0), dy = r(y1 - y0);
    const adx = Math.abs(dx), ady = Math.abs(dy);
    if (adx < 0.05 || ady < 0.05) return [[x0, y0], [x1, y1]];
    const sx = Math.sign(dx), sy = Math.sign(dy);
    if (adx >= ady) {
      const rawLead = (adx - ady) * bias;
      const lead = rawLead > 0.5 ? r(rawLead) : 0;
      const pts = [[x0, y0]];
      if (lead > 0) pts.push([r(x0 + sx * lead), y0]);
      const diagX = r(x0 + sx * (lead + ady));
      pts.push([diagX, y1]);
      if (Math.abs(x1 - diagX) > 0.5) pts.push([x1, y1]);
      return pts;
    }
    const rawVLead = (ady - adx) * bias;
    const vLead = rawVLead > 0.5 ? r(rawVLead) : 0;
    const pts = [[x0, y0]];
    if (vLead > 0) pts.push([x0, r(y0 + sy * vLead)]);
    const diagY = r(y0 + sy * (vLead + adx));
    pts.push([x1, diagY]);
    if (Math.abs(y1 - diagY) > 0.5) pts.push([x1, y1]);
    return pts;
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
      const offset = start + (walked / total) * travelShare;
      const opacity = i === points.length - 1 ? 0 : maxPulseOpacity;
      frames.push(at(offset, points[i][0], points[i][1], opacity));
    }
    if (end < 1) frames.push(at(1, points.at(-1)[0], points.at(-1)[1], 0));
    return frames;
  }

  function buildMinimap(spec, blockX, blockY, maxW, isLeft) {
    const rng = makeRng(spec.seed);
    const hitSet = new Set(spec.hits);
    const missSet = new Set(spec.misses);
    const rects = [];
    const anchors = [];
    let indent = 0;

    for (let i = 0; i < spec.lines; i++) {
      const isHit = hitSet.has(i);
      const isMiss = missSet.has(i);
      if (!isHit && !isMiss && i > 2 && i < spec.lines - 2 && rng() < 0.12) {
        indent = 0;
        continue;
      }
      if (rng() < 0.48) indent = Math.min(3, indent + 1);
      else if (rng() < 0.45) indent = Math.max(0, indent - 1);

      const y = blockY + i * linePitch;
      let cursor = blockX + (isHit || isMiss ? Math.min(1, indent) : indent) * 8;
      const tokens = isHit || isMiss ? 2 + Math.floor(rng() * 2) : 2 + Math.floor(rng() * 4);
      const fill = isHit ? "var(--cov-hit)" : isMiss ? "var(--cov-miss)" : "var(--code-bar)";
      const lineStart = cursor;
      let lineEnd = cursor;

      for (let t = 0; t < tokens; t++) {
        const w = Math.round((isHit || isMiss ? 24 : 12) + rng() * (isHit || isMiss ? 44 : 32));
        if (cursor + w > blockX + maxW) break;
        const opacity = isHit || isMiss ? 1 : (0.65 + rng() * 0.35).toFixed(2);
        rects.push(\`<rect x="\${cursor}" y="\${y.toFixed(1)}" width="\${w}" height="\${barHeight}" rx="0.8" fill="\${fill}" opacity="\${opacity}"/>\`);
        lineEnd = cursor + w;
        cursor += w + 4 + Math.round(rng() * 4);
      }

      if ((isHit || isMiss) && lineEnd > lineStart) {
        anchors.push({
          innerX: isLeft ? lineEnd + blockPad : lineStart - blockPad,
          outerX: isLeft ? lineStart - blockPad : lineEnd + blockPad,
          y: y + barHeight / 2,
          state: isHit ? 1 : 2
        });
      }
    }
    const group = \`<g class="minimap" opacity="\${spec.opacity}">\${rects.join("")}</g>\`;
    return { group, anchors, top: blockY, bottom: blockY + spec.lines * linePitch };
  }

  function drawSide(svg, specs, isLeft, rowRects, frameTop, frameHeight) {
    svg.replaceChildren();
    const { width } = svg.getBoundingClientRect();
    if (width < minGutterWidth || !rowRects.length) return;
    svg.setAttribute("viewBox", \`0 0 \${width} \${frameHeight}\`);

    const edgeX = isLeft ? width : 0;
    const outward = isLeft ? -1 : 1;
    const compact = width < 180;
    const maxW = Math.round(compact ? Math.max(54, width * 0.72) : Math.max(108, Math.min(168, width * 0.27)));
    const minimapGroups = [];
    const wireParts = [];
    const nodeParts = [];
    const pulseSpecs = [];

    const rowAt = idx => rowRects[Math.min(idx, rowRects.length - 1)];
    const rowY = (idx, frac) => Math.round(rowAt(idx).top - frameTop + rowAt(idx).height * frac);

    const blocks = specs.map(spec => {
      const h = spec.lines * linePitch;
      const center = rowY(spec.row, spec.yFrac);
      const blockY = Math.max(16, Math.min(frameHeight - h - 16, Math.round(center - h * 0.35)));
      const inset = compact
        ? Math.round(Math.max(16, width * (spec.depth < 0.25 ? 0.22 : 0.62)))
        : Math.round(Math.max(24, width * spec.depth));
      const blockX = isLeft ? width - inset - maxW : inset;
      const built = buildMinimap(spec, blockX, blockY, maxW, isLeft);
      minimapGroups.push(built.group);
      return built;
    });

    const wireToken = tier => tier === "inner" ? "var(--wire-inner)"
      : tier === "mid" ? "var(--wire-mid)" : "var(--wire-outer)";

    const addWire = (pts, state, tier = "inner", animate = true) => {
      const coords = pts.map(p => \`\${p[0].toFixed(1)},\${p[1].toFixed(1)}\`).join(" ");
      wireParts.push(\`<polyline fill="none" stroke="\${wireToken(tier)}" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round" points="\${coords}"/>\`);
      if (animate) pulseSpecs.push({ points: pts, state });
    };
    const addRoot = (x, y) => {
      nodeParts.push(\`<circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="2.25" fill="var(--knockout)" stroke="var(--node-accent)" stroke-width="1.15"/><circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="0.85" fill="var(--node-accent)"/>\`);
    };
    const addFork = (x, y) => {
      nodeParts.push(\`<circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="2" fill="var(--knockout)" stroke="var(--node-accent)" stroke-width="1.1"/>\`);
    };
    const addLeaf = (x, y, state) => {
      const color = state === 1 ? "var(--cov-hit)" : "var(--cov-miss)";
      nodeParts.push(\`<circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="2.2" fill="var(--knockout)" stroke="\${color}" stroke-width="1.1"/><circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="0.9" fill="\${color}"/>\`);
    };

    const a0 = { x: edgeX, y: rowY(0, 0.14) };
    const a1 = { x: edgeX, y: rowY(0, 0.50) };
    const a2 = { x: edgeX, y: rowY(1, 0.22) };
    const a3 = { x: edgeX, y: rowY(1, 0.78) };
    const a4 = { x: edgeX, y: rowY(2, 0.44) };

    // Alternate inner/outer X positions so trunks sweep diagonally at 45 degrees instead of dropping vertically.
    const j0 = { x: edgeX + outward * Math.round(width * 0.30), y: rowY(0, 0.34) };
    const j1 = { x: edgeX + outward * Math.round(width * 0.54), y: rowY(0, 0.62) };
    const j2 = { x: edgeX + outward * Math.round(width * 0.28), y: rowY(1, 0.04) };
    const j3 = { x: edgeX + outward * Math.round(width * 0.52), y: rowY(1, 0.48) };
    const j4 = { x: edgeX + outward * Math.round(width * 0.32), y: rowY(1, 0.90) };

    const [b0, b1, b2, b3, b4] = blocks;
    const t = (block, i) => block.anchors[Math.min(i, block.anchors.length - 1)];

    const upperInner = isLeft ? b1 : b0;
    const upperOuter = isLeft ? b0 : b1;
    const midInner = b2;
    const lowerOuter = b3;
    const bottomBlock = b4;

    if (upperInner.anchors.length) {
      const target = t(upperInner, 0);
      addWire(route45(a0.x, a0.y, target.innerX, target.y, 0.25), target.state, "inner");
      addRoot(a0.x, a0.y);
      addLeaf(target.innerX, target.y, target.state);

      const exit = t(upperInner, 1);
      addWire(route45(exit.outerX, exit.y, j0.x, j0.y, 0.25), exit.state, "inner");
      addLeaf(exit.outerX, exit.y, exit.state);
    }

    if (upperOuter.anchors.length) {
      const target = t(upperOuter, 0);
      addWire(route45(j0.x, j0.y, target.innerX, target.y, 0.3), target.state, "mid");
      addLeaf(target.innerX, target.y, target.state);

      const second = t(upperOuter, 1);
      addWire(route45(j1.x, j1.y, second.outerX, second.y, 0.25), second.state, "outer");
      addLeaf(second.outerX, second.y, second.state);
    }

    // Zig-zag 45-degree diagonal bus across the gutter (no long vertical shafts).
    addWire(route45(a1.x, a1.y, j0.x, j0.y, 0.4), 1, "inner");
    addWire(route45(j0.x, j0.y, j1.x, j1.y, 0.2), 1, "mid");
    addWire(route45(j1.x, j1.y, j2.x, j2.y, 0.2), 1, "mid");
    addRoot(a1.x, a1.y);
    addFork(j0.x, j0.y);
    addFork(j1.x, j1.y);
    addFork(j2.x, j2.y);

    if (midInner.anchors.length) {
      const target = t(midInner, 0);
      addWire(route45(a2.x, a2.y, target.innerX, target.y, 0.25), target.state, "inner");
      addRoot(a2.x, a2.y);
      addLeaf(target.innerX, target.y, target.state);

      const outer = t(midInner, 1);
      addWire(route45(j2.x, j2.y, outer.outerX, outer.y, 0.3), outer.state, "mid");
      addLeaf(outer.outerX, outer.y, outer.state);
    }

    addWire(route45(j2.x, j2.y, j3.x, j3.y, 0.25), 2, "mid");
    addWire(route45(j3.x, j3.y, j4.x, j4.y, 0.25), 1, "mid");
    addFork(j3.x, j3.y);
    addFork(j4.x, j4.y);

    if (lowerOuter.anchors.length) {
      const target = t(lowerOuter, 0);
      addWire(route45(j3.x, j3.y, target.innerX, target.y, 0.3), target.state, "outer");
      addLeaf(target.innerX, target.y, target.state);
    }

    addWire(route45(a3.x, a3.y, j4.x, j4.y, 0.35), 1, "inner");
    addRoot(a3.x, a3.y);

    if (bottomBlock.anchors.length) {
      const target = t(bottomBlock, 0);
      addWire(route45(j4.x, j4.y, target.outerX, target.y, 0.25), target.state, "mid");
      addLeaf(target.outerX, target.y, target.state);

      const back = t(bottomBlock, 1);
      addWire(route45(a4.x, a4.y, back.innerX, back.y, 0.25), back.state, "inner");
      addRoot(a4.x, a4.y);
      addLeaf(back.innerX, back.y, back.state);
    }

    const layer = document.createElementNS(ns, "g");
    layer.innerHTML = \`<g class="source-minimaps">\${minimapGroups.join("")}</g><g class="connectors">\${wireParts.join("")}</g><g class="connector-nodes">\${nodeParts.join("")}</g>\`;
    svg.append(layer);

    if (!motion.matches) return;
    const sideOffset = isLeft ? 0 : 0.37;
    pulseSpecs.forEach((spec, idx) => {
      const phase = (sideOffset + idx * 0.17) % (1 - travelShare);
      const frames = pulseFrames(spec.points, phase);
      if (!frames) return;
      const pulse = document.createElementNS(ns, "g");
      pulse.style.color = spec.state === 1 ? "var(--pulse-hit)" : "var(--pulse-miss)";
      pulse.style.opacity = "0";
      pulse.innerHTML = '<circle r="3.8" fill="currentColor" opacity=".22"/><circle r="1.4" fill="currentColor"/>';
      svg.append(pulse);
      const anim = pulse.animate(frames, cycle);
      anim.startTime = 0;
    });
  }

  function redraw() {
    const frameRect = frame.getBoundingClientRect();
    const rowRects = [...document.querySelectorAll(".row")].map(el => el.getBoundingClientRect());
    drawSide(leftSvg, leftSpecs, true, rowRects, frameRect.top, frameRect.height);
    drawSide(rightSvg, rightSpecs, false, rowRects, frameRect.top, frameRect.height);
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
  --knockout: var(--page);
  --wash: light-dark(rgb(31 148 184 / 0.025), rgb(31 148 184 / 0.03));
  --wire-inner: light-dark(rgb(36 132 164 / 0.38), rgb(72 184 220 / 0.42));
  --wire-mid: light-dark(rgb(36 132 164 / 0.27), rgb(64 168 204 / 0.30));
  --wire-outer: light-dark(rgb(36 132 164 / 0.16), rgb(56 148 181 / 0.18));
  --node-accent: light-dark(#2484a4, #48b8dc);
  --node-glow: light-dark(rgb(36 132 164 / 0.30), rgb(72 184 220 / 0.42));
  --code-bar: light-dark(oklch(42% 0.025 var(--hue) / 0.28), oklch(76% 0.03 var(--hue) / 0.34));
  --cov-hit: light-dark(oklch(52% 0.12 172 / 0.80), oklch(78% 0.12 175 / 0.86));
  --cov-miss: light-dark(oklch(56% 0.14 45 / 0.80), oklch(72% 0.14 45 / 0.86));
  --pulse-hit: light-dark(#1d8a7a, #72dfcb);
  --pulse-miss: light-dark(#c66a2b, #e89b62);
}
.gutter-art {
  position: absolute; top: 0; bottom: 0; height: 100%;
  width: calc(50% - min(45.5%, 37rem)); overflow: visible;
}
.gutter-left {
  left: 0;
  background:
    radial-gradient(ellipse 36% 18% at 78% 24%, var(--wash) 0%, transparent 100%),
    radial-gradient(ellipse 34% 18% at 74% 58%, var(--wash) 0%, transparent 100%),
    radial-gradient(ellipse 30% 16% at 70% 84%, var(--wash) 0%, transparent 100%);
  mask-image: linear-gradient(to left, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 32%, rgb(0 0 0 / 0.22) 56%, rgb(0 0 0 / 0.04) 76%, transparent 90%);
}
.gutter-right {
  right: 0;
  background:
    radial-gradient(ellipse 36% 18% at 22% 24%, var(--wash) 0%, transparent 100%),
    radial-gradient(ellipse 34% 18% at 26% 58%, var(--wash) 0%, transparent 100%),
    radial-gradient(ellipse 30% 16% at 30% 84%, var(--wash) 0%, transparent 100%);
  mask-image: linear-gradient(to right, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 32%, rgb(0 0 0 / 0.22) 56%, rgb(0 0 0 / 0.04) 76%, transparent 90%);
}
.connector-nodes { filter: drop-shadow(0 0 1.6px var(--node-glow)); }
@media (max-width: 96rem) {
  .gutter-left {
    mask-image: linear-gradient(to left, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 55%, rgb(0 0 0 / 0.35) 82%, transparent 100%);
  }
  .gutter-right {
    mask-image: linear-gradient(to right, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 55%, rgb(0 0 0 / 0.35) 82%, transparent 100%);
  }
}
@media (max-width: 64rem) { .gutters { display: none; } }
@media print { .gutters { display: none; } }
`;

export const gutters = {
  styles: STYLES,
  markup: `<div class="gutters" aria-hidden="true"><svg class="gutter-art gutter-left"></svg><svg class="gutter-art gutter-right"></svg></div>`,
  script: `<script>${gutterSource}\nrenderGutters(${JSON.stringify(LEFT_MINIMAPS)}, ${JSON.stringify(RIGHT_MINIMAPS)});</script>`
};

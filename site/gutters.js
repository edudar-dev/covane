// Wide-screen side gutters: traced directly from covane's reference mockup.
// 5-layer composition with ambient radial washes, 10 depth-tiered source-code minimaps
// (5 left, 5 right) with full-width coverage highlight bands, exact 0/45/90-degree
// branching connector trees from content-side circular tips to every highlighted line,
// knockout glow nodes, horizontal edge fade-out, and staggered document-timeline pulses.

// 10 unique minimap groups (5 left, 5 right) with depth-tiered opacity and 2 highlighted lines each.
const LEFT_MINIMAPS = [
  { id: "L0", opacity: 0.56, lines: 28, seed: 11, upperColor: "cyan", lowerColor: "miss" },
  { id: "L1", opacity: 0.74, lines: 30, seed: 23, upperColor: "hit", lowerColor: "cyan" },
  { id: "L2", opacity: 0.70, lines: 30, seed: 37, upperColor: "hit", lowerColor: "miss" },
  { id: "L3", opacity: 0.54, lines: 28, seed: 53, upperColor: "hit", lowerColor: "cyan" },
  { id: "L4", opacity: 0.62, lines: 30, seed: 71, upperColor: "cyan", lowerColor: "hit" }
];

const RIGHT_MINIMAPS = [
  { id: "R0", opacity: 0.74, lines: 30, seed: 17, upperColor: "hit", lowerColor: "cyan" },
  { id: "R1", opacity: 0.56, lines: 28, seed: 31, upperColor: "cyan", lowerColor: "miss" },
  { id: "R2", opacity: 0.70, lines: 30, seed: 47, upperColor: "hit", lowerColor: "cyan" },
  { id: "R3", opacity: 0.54, lines: 28, seed: 61, upperColor: "miss", lowerColor: "hit" },
  { id: "R4", opacity: 0.62, lines: 30, seed: 79, upperColor: "cyan", lowerColor: "hit" }
];

// Keep browser code as source literals because Wrangler rewrites JavaScript functions when bundling.
const gutterSource = `function renderGutters(leftSpecs, rightSpecs) {
  const ns = "http://www.w3.org/2000/svg";
  const motion = matchMedia("(prefers-reduced-motion: no-preference)");
  const frame = document.querySelector(".frame");
  const leftSvg = document.querySelector(".gutter-left");
  const rightSvg = document.querySelector(".gutter-right");
  if (!frame || !leftSvg || !rightSvg) return;

  const barHeight = 1.65;
  const minGutterWidth = 36;
  const bannerPeriod = 12000;
  const travelDuration = 3120;
  const maxConcurrentPulses = 2;
  const maxPulseOpacity = 0.58;

  // Deterministic PRNG for unique, syntax-like multi-token minimap lines per block.
  function makeRng(seed) {
    let s = seed >>> 0;
    return () => {
      s = (Math.imul(s, 1664525) + 1013904223) >>> 0;
      return s / 4294967296;
    };
  }

  // Ensure exact 0/45/90-degree segments between two endpoints.
  function route45(x0, y0, x1, y1, bias = 0.35) {
    const r = v => Math.round(v * 10) / 10;
    x0 = r(x0); y0 = r(y0); x1 = r(x1); y1 = r(y1);
    const dx = r(x1 - x0), dy = r(y1 - y0);
    const adx = Math.abs(dx), ady = Math.abs(dy);
    if (adx < 0.05 || ady < 0.05) return [[x0, y0], [x1, y1]];
    const sx = Math.sign(dx), sy = Math.sign(dy);
    if (adx >= ady) {
      const lead = (adx - ady) * bias > 0.5 ? r((adx - ady) * bias) : 0;
      const pts = [[x0, y0]];
      if (lead > 0) pts.push([r(x0 + sx * lead), y0]);
      const diagX = r(x0 + sx * (lead + ady));
      pts.push([diagX, y1]);
      if (Math.abs(x1 - diagX) > 0.5) pts.push([x1, y1]);
      return pts;
    }
    const leadY = (ady - adx) * bias > 0.5 ? r((ady - adx) * bias) : 0;
    const pts = [[x0, y0]];
    if (leadY > 0) pts.push([x0, r(y0 + sy * leadY)]);
    const diagY = r(y0 + sy * (leadY + adx));
    pts.push([x1, diagY]);
    if (Math.abs(y1 - diagY) > 0.5) pts.push([x1, y1]);
    return pts;
  }

  function pulseFrames(points, phase, travelShare) {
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
      const length = segs[i - 1];
      const halfway = total / 2;
      if (walked < halfway && walked + length > halfway) {
        const fraction = (halfway - walked) / length;
        const [x, y] = points[i - 1].map((value, axis) => value + (points[i][axis] - value) * fraction);
        frames.push(at(start + travelShare / 2, x, y, maxPulseOpacity));
      }
      walked += length;
      const progress = walked / total;
      const opacity = maxPulseOpacity * (1 - Math.abs(2 * progress - 1));
      frames.push(at(start + progress * travelShare, points[i][0], points[i][1], opacity));
    }
    if (end < 1) frames.push(at(1, points.at(-1)[0], points.at(-1)[1], 0));
    return frames;
  }

  function colorVar(name) {
    return name === "hit" ? "var(--cov-hit)" : name === "miss" ? "var(--cov-miss)" : "var(--cov-cyan)";
  }

  // Build a minimap block whose two highlighted lines align exactly to upperY and lowerY.
  function buildMinimap(spec, leafX, upperY, lowerY, maxW, isLeft) {
    const rng = makeRng(spec.seed);
    const pad = 7;
    const blockX = isLeft ? leafX - pad - maxW : leafX + pad;
    const spanY = Math.max(44, lowerY - upperY);
    const hiA = 5;
    const hiB = spec.lines - 6;
    const pitch = spanY / (hiB - hiA);
    const topY = upperY - hiA * pitch;
    const rects = [];
    let indent = 0;

    for (let i = 0; i < spec.lines; i++) {
      const isUpper = i === hiA;
      const isLower = i === hiB;
      const isHi = isUpper || isLower;
      if (!isHi && i > 2 && i < spec.lines - 2 && rng() < 0.11) {
        indent = 0;
        continue;
      }
      if (rng() < 0.48) indent = Math.min(3, indent + 1);
      else if (rng() < 0.45) indent = Math.max(0, indent - 1);

      const y = isUpper ? upperY : isLower ? lowerY : (topY + i * pitch);
      const fill = isUpper ? colorVar(spec.upperColor) : isLower ? colorVar(spec.lowerColor) : "var(--code-bar)";

      if (isHi) {
        rects.push(\`<rect x="\${blockX.toFixed(1)}" y="\${(y - 2.6).toFixed(1)}" width="\${maxW}" height="5.4" rx="1.4" fill="\${fill}" opacity="0.16"/>\`);
      }

      let cursor = blockX + (isHi ? 4 : indent * 7);
      const tokens = isHi ? 3 + Math.floor(rng() * 2) : 2 + Math.floor(rng() * 4);
      for (let t = 0; t < tokens; t++) {
        const w = Math.round((isHi ? 22 : 11) + rng() * (isHi ? 34 : 28));
        if (cursor + w > blockX + maxW - 2) break;
        const opacity = isHi ? "0.96" : (0.58 + rng() * 0.36).toFixed(2);
        rects.push(\`<rect x="\${cursor.toFixed(1)}" y="\${(y - barHeight / 2).toFixed(1)}" width="\${w}" height="\${barHeight}" rx="0.8" fill="\${fill}" opacity="\${opacity}"/>\`);
        cursor += w + 4 + Math.round(rng() * 4);
      }
    }
    return \`<g class="minimap" opacity="\${spec.opacity}">\${rects.join("")}</g>\`;
  }

  function makeDrawer(wires, nodes, pulses) {
    const wireToken = tier => tier === "inner" ? "var(--wire-inner)"
      : tier === "mid" ? "var(--wire-mid)" : "var(--wire-outer)";
    return {
      wire(pts, color = "cyan", tier = "inner", animate = true) {
        const coords = pts.map(p => \`\${p[0].toFixed(1)},\${p[1].toFixed(1)}\`).join(" ");
        wires.push(\`<polyline fill="none" stroke="\${wireToken(tier)}" stroke-width="0.95" stroke-linecap="round" stroke-linejoin="round" points="\${coords}"/>\`);
        if (animate) pulses.push({ points: pts, color });
      },
      root(x, y) {
        nodes.push(\`<circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="2.25" fill="var(--knockout)" stroke="var(--node-accent)" stroke-width="1.15"/><circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="0.85" fill="var(--node-accent)"/>\`);
      },
      fork(x, y) {
        nodes.push(\`<circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="2" fill="var(--knockout)" stroke="var(--node-accent)" stroke-width="1.1"/>\`);
      },
      leaf(x, y, color) {
        const stroke = colorVar(color);
        nodes.push(\`<circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="2.2" fill="var(--knockout)" stroke="\${stroke}" stroke-width="1.1"/><circle cx="\${x.toFixed(1)}" cy="\${y.toFixed(1)}" r="0.9" fill="\${stroke}"/>\`);
      }
    };
  }

  function mountSide(svg, minimaps, wires, nodes, pulses) {
    const layer = document.createElementNS(ns, "g");
    layer.innerHTML = \`<g class="source-minimaps">\${minimaps.join("")}</g><g class="connectors">\${wires.join("")}</g><g class="connector-nodes">\${nodes.join("")}</g>\`;
    svg.append(layer);

    return motion.matches ? pulses.map(spec => ({ ...spec, svg })) : [];
  }

  function animatePulses(left, right) {
    const pulses = [];
    for (let i = 0; i < Math.max(left.length, right.length); i++) {
      if (left[i]) pulses.push(left[i]);
      if (right[i]) pulses.push(right[i]);
    }
    if (!pulses.length) return;

    // One extra slot keeps the last travel window inside the cycle. Round up to
    // a banner period so redraws preserve a shared document-timeline rhythm.
    const slots = pulses.length + 1;
    const duration = Math.ceil(slots * travelDuration / maxConcurrentPulses / bannerPeriod) * bannerPeriod;
    const cycle = { duration, iterations: Infinity, easing: "linear" };
    const travelShare = travelDuration / duration;
    pulses.forEach((spec, idx) => {
      const frames = pulseFrames(spec.points, idx / slots, travelShare);
      if (!frames) return;
      const pulse = document.createElementNS(ns, "g");
      pulse.style.color = spec.color === "miss" ? "var(--pulse-miss)" : "var(--pulse-hit)";
      pulse.style.opacity = "0";
      pulse.innerHTML = '<circle r="3.8" fill="currentColor" opacity=".22"/><circle r="1.4" fill="currentColor"/>';
      spec.svg.append(pulse);
      const anim = pulse.animate(frames, cycle);
      anim.startTime = 0;
    });
  }

  function drawLeft(svg, specs, rowRects, frameTop, frameHeight) {
    svg.replaceChildren();
    const { width } = svg.getBoundingClientRect();
    if (width < minGutterWidth || !rowRects.length) return [];
    svg.setAttribute("viewBox", \`0 0 \${width} \${frameHeight}\`);

    const rowAt = idx => rowRects[Math.min(idx, rowRects.length - 1)];
    const rowY = (idx, frac) => Math.round(rowAt(idx).top - frameTop + rowAt(idx).height * frac);
    const footY = Math.round(rowRects.at(-1).bottom - frameTop);

    // Virtual minimum layout span ensures narrow gutters project outward away from content.
    const layoutW = Math.max(width, 540);
    const k = Math.max(0.62, Math.min(1.0, layoutW / 960));
    const u = v => Math.round(v * k);
    const lx = dist => Math.round(width - dist * k);
    const rootX = width - 10;
    const maxW = Math.round(Math.max(118, Math.min(168, layoutW * 0.25)));

    const minimaps = [], wires = [], nodes = [], pulses = [];
    const d = makeDrawer(wires, nodes, pulses);

    // Traced mockup anchor Y coordinates mapped to live rows.
    const a0Y = rowY(0, 0.28);
    const a1Y = rowY(0, 0.68);
    const a2Y = rowY(1, 0.42);
    const a3Y = rowY(rowRects.length - 1, 0.18);
    const a4Y = Math.min(frameHeight - 24, footY + 12);

    // Minimap leaf coordinates (inner edge of each highlighted line).
    const l1X = lx(164), l1TopY = Math.max(28, a0Y - u(94)), l1BotY = a0Y;
    const l0X = lx(450), l0MidY = Math.round((a0Y + a1Y) / 2), l0TopY = l0MidY - u(44), l0BotY = l0MidY + u(44);
    const l2X = lx(152), l2TopY = a1Y + u(76), l2BotY = Math.max(l2TopY + u(76), a2Y - u(84));
    const l3X = lx(470), l3TopY = a2Y - u(26), l3BotY = a2Y + u(68);
    const l4X = lx(310), l4TopY = a3Y + u(82), l4BotY = Math.max(l4TopY + u(76), a4Y - u(12));

    // Fork coordinates matching covane_left_grid.png.
    const f0 = [lx(94), a0Y];
    const f1 = [lx(330), l0MidY];
    const f1b = [lx(392), l0MidY];
    const f2 = [lx(94), a1Y];
    const f3 = [lx(94), a2Y];
    const f4 = [lx(310), a2Y];
    const f5 = [lx(388), l3BotY];
    const f6 = [lx(118), a3Y];

    // Render 5 unique depth-tiered minimaps aligned exactly to their leaf connectors.
    minimaps.push(buildMinimap(specs[0], l0X, l0TopY, l0BotY, maxW, true));
    minimaps.push(buildMinimap(specs[1], l1X, l1TopY, l1BotY, maxW, true));
    minimaps.push(buildMinimap(specs[2], l2X, l2TopY, l2BotY, maxW, true));
    minimaps.push(buildMinimap(specs[3], l3X, l3TopY, l3BotY, maxW, true));
    minimaps.push(buildMinimap(specs[4], l4X, l4TopY, l4BotY, maxW, true));

    // A0 -> F0 -> L1 upper/lower + down-left to F1 -> L0 upper/lower
    d.wire([[rootX, a0Y], f0], "cyan", "inner");
    d.wire(route45(f0[0], f0[1], l1X, l1TopY, 0.22), "hit", "inner");
    d.wire([f0, [l1X, l1BotY]], "cyan", "inner");
    d.wire(route45(f0[0], f0[1], f1[0], f1[1], 0.14), "cyan", "mid");
    d.wire([f1, f1b], "cyan", "mid");
    d.wire(route45(f1b[0], f1b[1], l0X, l0TopY, 0.08), "cyan", "outer");
    d.wire(route45(f1b[0], f1b[1], l0X, l0BotY, 0.08), "miss", "outer");

    // A1 -> F2 -> up-left to F1 + down-left to L2 upper
    d.wire([[rootX, a1Y], f2], "hit", "inner");
    d.wire(route45(f2[0], f2[1], f1[0], f1[1], 0.18), "cyan", "mid");
    d.wire(route45(f2[0], f2[1], l2X, l2TopY, 0.18), "hit", "inner");

    // A2 -> F3 -> up-left to L2 lower + left to F4 -> L3 upper + F5 -> L3 lower
    d.wire([[rootX, a2Y], f3], "hit", "inner");
    d.wire(route45(f3[0], f3[1], l2X, l2BotY, 0.18), "miss", "inner");
    d.wire([f3, f4], "hit", "mid");
    d.wire(route45(f4[0], f4[1], l3X, l3TopY, 0.12), "hit", "outer");
    d.wire(route45(f4[0], f4[1], f5[0], f5[1], 0.12), "cyan", "mid");
    d.wire([f5, [l3X, l3BotY]], "cyan", "outer");

    // A3 -> F6 -> up-left to F5 + down-left to L4 upper
    d.wire([[rootX, a3Y], f6], "cyan", "inner");
    d.wire(route45(f6[0], f6[1], f5[0], f5[1], 0.18), "cyan", "mid");
    d.wire(route45(f6[0], f6[1], l4X, l4TopY, 0.12), "cyan", "inner");

    // A4 -> L4 lower
    d.wire(route45(rootX, a4Y, l4X, l4BotY, 0.55), "hit", "inner");

    // Content-side circular root connectors, intermediate forks, and colored leaf nodes.
    for (const y of [a0Y, a1Y, a2Y, a3Y, a4Y]) d.root(rootX, y);
    for (const [fx, fy] of [f0, f1, f1b, f2, f3, f4, f5, f6]) d.fork(fx, fy);
    d.leaf(l0X, l0TopY, specs[0].upperColor); d.leaf(l0X, l0BotY, specs[0].lowerColor);
    d.leaf(l1X, l1TopY, specs[1].upperColor); d.leaf(l1X, l1BotY, specs[1].lowerColor);
    d.leaf(l2X, l2TopY, specs[2].upperColor); d.leaf(l2X, l2BotY, specs[2].lowerColor);
    d.leaf(l3X, l3TopY, specs[3].upperColor); d.leaf(l3X, l3BotY, specs[3].lowerColor);
    d.leaf(l4X, l4TopY, specs[4].upperColor); d.leaf(l4X, l4BotY, specs[4].lowerColor);

    return mountSide(svg, minimaps, wires, nodes, pulses);
  }

  function drawRight(svg, specs, rowRects, frameTop, frameHeight) {
    svg.replaceChildren();
    const { width } = svg.getBoundingClientRect();
    if (width < minGutterWidth || !rowRects.length) return [];
    svg.setAttribute("viewBox", \`0 0 \${width} \${frameHeight}\`);

    const rowAt = idx => rowRects[Math.min(idx, rowRects.length - 1)];
    const rowY = (idx, frac) => Math.round(rowAt(idx).top - frameTop + rowAt(idx).height * frac);
    const div1Y = Math.round(rowAt(1).top - frameTop);
    const footY = Math.round(rowRects.at(-1).bottom - frameTop);

    const layoutW = Math.max(width, 540);
    const k = Math.max(0.62, Math.min(1.0, layoutW / 960));
    const u = v => Math.round(v * k);
    const rx = dist => Math.round(dist * k);
    const rootX = 10;
    const maxW = Math.round(Math.max(118, Math.min(168, layoutW * 0.25)));

    const minimaps = [], wires = [], nodes = [], pulses = [];
    const d = makeDrawer(wires, nodes, pulses);

    // Traced mockup anchor Y coordinates mapped to live rows.
    const a0Y = rowY(0, 0.28);
    const a1Y = div1Y - 4;
    const a2Y = rowY(1, 0.84);
    const a3Y = Math.min(frameHeight - 28, footY - 8);

    // Minimap leaf coordinates (inner edge of each highlighted line).
    const r0X = rx(154), r0TopY = Math.max(28, a0Y - u(94)), r0BotY = a0Y;
    const r1X = rx(460), r1MidY = a0Y + u(92), r1TopY = r1MidY - u(44), r1BotY = r1MidY + u(44);
    const r2X = rx(144), r2TopY = a1Y + u(76), r2BotY = Math.max(r2TopY + u(76), a2Y - u(72));
    const r3X = rx(480), r3TopY = a2Y - u(62), r3BotY = a2Y + u(34);
    const r4X = rx(300), r4TopY = a3Y - u(68), r4BotY = Math.min(frameHeight - 20, a3Y + u(14));

    // Fork coordinates matching covane_right_grid.png.
    const f0 = [rx(84), a0Y];
    const f1 = [rx(340), r1MidY];
    const f1b = [rx(400), r1MidY];
    const f2 = [rx(92), a1Y];
    const f3 = [rx(278), a1Y - u(44)];
    const f4 = [rx(92), a2Y];
    const f5 = [rx(206), a2Y];
    const f6 = [rx(246), r4TopY];
    const f7 = [rx(178), a3Y];

    minimaps.push(buildMinimap(specs[0], r0X, r0TopY, r0BotY, maxW, false));
    minimaps.push(buildMinimap(specs[1], r1X, r1TopY, r1BotY, maxW, false));
    minimaps.push(buildMinimap(specs[2], r2X, r2TopY, r2BotY, maxW, false));
    minimaps.push(buildMinimap(specs[3], r3X, r3TopY, r3BotY, maxW, false));
    minimaps.push(buildMinimap(specs[4], r4X, r4TopY, r4BotY, maxW, false));

    // A0 -> F0 -> R0 upper/lower + down-right to F1 -> F1b -> R1 upper/lower
    d.wire([[rootX, a0Y], f0], "cyan", "inner");
    d.wire(route45(f0[0], f0[1], r0X, r0TopY, 0.22), "hit", "inner");
    d.wire([f0, [r0X, r0BotY]], "cyan", "inner");
    d.wire(route45(f0[0], f0[1], f1[0], f1[1], 0.14), "cyan", "mid");
    d.wire([f1, f1b], "cyan", "mid");
    d.wire(route45(f1b[0], f1b[1], r1X, r1TopY, 0.08), "cyan", "outer");
    d.wire(route45(f1b[0], f1b[1], r1X, r1BotY, 0.08), "miss", "outer");

    // A1 -> F2 -> up-right to F3 (branches to F1 and down-right to R3 upper) + down-right to R2 upper
    d.wire([[rootX, a1Y], f2], "hit", "inner");
    d.wire(route45(f2[0], f2[1], f3[0], f3[1], 0.12), "cyan", "mid");
    d.wire(route45(f3[0], f3[1], f1[0], f1[1], 0.12), "cyan", "mid");
    d.wire(route45(f3[0], f3[1], r3X, r3TopY, 0.16), "miss", "outer");
    d.wire(route45(f2[0], f2[1], r2X, r2TopY, 0.18), "hit", "inner");

    // A2 -> F4 -> up-right to R2 lower + right to F5 -> R3 lower & down-right to F6 -> R4 upper
    d.wire([[rootX, a2Y], f4], "cyan", "inner");
    d.wire(route45(f4[0], f4[1], r2X, r2BotY, 0.18), "cyan", "inner");
    d.wire([f4, f5], "cyan", "inner");
    d.wire(route45(f5[0], f5[1], r3X, r3BotY, 0.45), "hit", "outer");
    d.wire(route45(f5[0], f5[1], f6[0], f6[1], 0.72), "cyan", "mid");
    d.wire([f6, [r4X, r4TopY]], "cyan", "inner");

    // A3 -> F7 -> up-right to F6 + right-down to R4 lower
    d.wire([[rootX, a3Y], f7], "hit", "inner");
    d.wire(route45(f7[0], f7[1], f6[0], f6[1], 0.05), "cyan", "mid");
    d.wire(route45(f7[0], f7[1], r4X, r4BotY, 0.35), "hit", "inner");

    for (const y of [a0Y, a1Y, a2Y, a3Y]) d.root(rootX, y);
    for (const [fx, fy] of [f0, f1, f1b, f2, f3, f4, f5, f6, f7]) d.fork(fx, fy);
    d.leaf(r0X, r0TopY, specs[0].upperColor); d.leaf(r0X, r0BotY, specs[0].lowerColor);
    d.leaf(r1X, r1TopY, specs[1].upperColor); d.leaf(r1X, r1BotY, specs[1].lowerColor);
    d.leaf(r2X, r2TopY, specs[2].upperColor); d.leaf(r2X, r2BotY, specs[2].lowerColor);
    d.leaf(r3X, r3TopY, specs[3].upperColor); d.leaf(r3X, r3BotY, specs[3].lowerColor);
    d.leaf(r4X, r4TopY, specs[4].upperColor); d.leaf(r4X, r4BotY, specs[4].lowerColor);

    return mountSide(svg, minimaps, wires, nodes, pulses);
  }

  function redraw() {
    const frameRect = frame.getBoundingClientRect();
    const rowRects = [...document.querySelectorAll(".row")].map(el => el.getBoundingClientRect());
    const left = drawLeft(leftSvg, leftSpecs, rowRects, frameRect.top, frameRect.height);
    const right = drawRight(rightSvg, rightSpecs, rowRects, frameRect.top, frameRect.height);
    animatePulses(left, right);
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
  --wash: light-dark(rgb(31 148 184 / 0.024), rgb(31 148 184 / 0.032));
  --wire-inner: light-dark(rgb(36 132 164 / 0.44), rgb(72 184 220 / 0.48));
  --wire-mid: light-dark(rgb(36 132 164 / 0.32), rgb(64 168 204 / 0.36));
  --wire-outer: light-dark(rgb(36 132 164 / 0.26), rgb(56 148 181 / 0.30));
  --node-accent: light-dark(#2484a4, #48b8dc);
  --node-glow: light-dark(rgb(36 132 164 / 0.32), rgb(72 184 220 / 0.46));
  --code-bar: light-dark(oklch(42% 0.025 var(--hue) / 0.30), oklch(76% 0.03 var(--hue) / 0.34));
  --cov-cyan: light-dark(oklch(52% 0.12 215 / 0.84), oklch(80% 0.11 215 / 0.90));
  --cov-hit: light-dark(oklch(52% 0.12 172 / 0.82), oklch(78% 0.12 175 / 0.88));
  --cov-miss: light-dark(oklch(56% 0.14 48 / 0.82), oklch(74% 0.13 52 / 0.88));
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
  mask-image: linear-gradient(to left, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 46%, rgb(0 0 0 / 0.56) 68%, rgb(0 0 0 / 0.16) 84%, transparent 96%);
}
.gutter-right {
  right: 0;
  background:
    radial-gradient(ellipse 36% 18% at 22% 24%, var(--wash) 0%, transparent 100%),
    radial-gradient(ellipse 34% 18% at 26% 58%, var(--wash) 0%, transparent 100%),
    radial-gradient(ellipse 30% 16% at 30% 84%, var(--wash) 0%, transparent 100%);
  mask-image: linear-gradient(to right, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 46%, rgb(0 0 0 / 0.56) 68%, rgb(0 0 0 / 0.16) 84%, transparent 96%);
}
.connector-nodes { filter: drop-shadow(0 0 1.6px var(--node-glow)); }
@media (max-width: 96rem) {
  .gutter-left {
    mask-image: linear-gradient(to left, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 58%, rgb(0 0 0 / 0.38) 82%, transparent 100%);
  }
  .gutter-right {
    mask-image: linear-gradient(to right, rgb(0 0 0 / 1) 0%, rgb(0 0 0 / 1) 58%, rgb(0 0 0 / 0.38) 82%, transparent 100%);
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

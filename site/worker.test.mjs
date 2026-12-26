// Run with: node --test site/worker.test.mjs
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { afterEach, beforeEach, test } from "node:test";
import { runInNewContext } from "node:vm";
import { edition } from "./edition.js";
import worker from "./worker.js";

const DOWNLOADS = "https://github.com/edudar-dev/covane/releases";
const IMAGES = "https://raw.githubusercontent.com/edudar-dev/covane/main/docs/images";
const SCREENSHOTS = [
  "coverage-light.png",
  "coverage-dark.png",
  "phone-coverage.png",
  "source.png",
  "phone-source.png",
  "tests.png",
  "history.png"
];
const TAG = "v1.2.3";
const SCRIPT = "echo installer\n";
const realFetch = globalThis.fetch;
const realConsoleError = console.error;
const realConsoleWarn = console.warn;

beforeEach(() => serveUpstream({ [DOWNLOADS + "/latest"]: () =>
  new Response(null, { status: 302, headers: { location: DOWNLOADS + "/tag/" + TAG } }) }));

afterEach(() => {
  globalThis.fetch = realFetch;
  console.error = realConsoleError;
  console.warn = realConsoleWarn;
});

// Stands in for GitHub: `replies` maps a URL to the response it gets.
function serveUpstream(replies) {
  console.error = () => {};
  console.warn = () => {};
  globalThis.fetch = async (url) => {
    const reply = replies[url];
    if (!reply) throw new Error("unreachable: " + url);
    return reply();
  };
}

function latestRelease(filename, asset) {
  const tagged = `${DOWNLOADS}/download/${TAG}/${filename}`;
  return {
    [`${DOWNLOADS}/latest/download/${filename}`]: () =>
      new Response(null, { status: 302, headers: { location: tagged } }),
    [tagged]: asset
  };
}

const get = (path) => worker.fetch(new Request("https://covane.edudar.dev" + path));

for (const filename of ["install.sh", "install.ps1"]) {
  test(`${filename} comes from the latest release without the REST API`, async () => {
    serveUpstream(latestRelease(filename, () => new Response(SCRIPT)));
    const response = await get("/" + filename);
    assert.equal(response.status, 200);
    assert.equal(await response.text(), SCRIPT);
    assert.equal(response.headers.get("x-covane-release"), TAG);
  });
}

async function assertFetchFailure(response) {
  assert.equal(response.status, 502);
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.match(await response.text(), /Could not fetch install\.sh/);
}

async function page() {
  const response = await get("/");
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("content-type"), "text/html; charset=utf-8");
  return response.text();
}

test("the masthead links the current release", async () => {
  serveUpstream({ [DOWNLOADS + "/latest"]: () =>
    new Response(null, { status: 302, headers: { location: DOWNLOADS + "/tag/" + TAG } }) });
  assert.match(await page(), new RegExp(`href="${DOWNLOADS}/tag/${TAG}">${TAG}</a>`));
});

test("an invalid release redirect omits the version", async () => {
  serveUpstream({ [DOWNLOADS + "/latest"]: () =>
    new Response(null, { status: 302, headers: { location: DOWNLOADS + "/tag/<bad>" } }) });
  assert.doesNotMatch(await page(), /class="version"|<bad>/);
});

test("a failed latest-release lookup omits the version", async () => {
  serveUpstream({});
  assert.doesNotMatch(await page(), /class="version"/);
});

test("the masthead has the icon, the name and the product links", async () => {
  const html = await page();
  assert.match(html, /<svg class="icon"[\s\S]*?<\/svg>\s*<h1>covane<\/h1>/);
  for (const href of [
    "https://github.com/edudar-dev/covane#readme",
    DOWNLOADS,
    "https://github.com/edudar-dev/covane"
  ]) {
    assert.ok(html.includes(`<a href="${href}" aria-label=`), href);
  }
});

test("the page draws the icon and the monochrome mark in assets/icons", async () => {
  const html = await page();
  for (const name of ["covane.svg", "covane-mono.svg"]) {
    const file = readFileSync(new URL("../assets/icons/" + name, import.meta.url), "utf8");
    for (const [shape] of file.matchAll(/<rect [^>]*\/>/g)) assert.ok(html.includes(shape), shape);
  }
});

test("the How it works icons share a crisp-edged pixel canvas", async () => {
  const [flow] = (await page()).match(/<div class="flow">[\s\S]*?\n<\/div>/);
  const icons = [...flow.matchAll(/<svg [^>]*>/g)].map(([icon]) => icon);
  assert.equal(icons.length, 3);
  for (const icon of icons) {
    assert.match(icon, /viewBox="0 0 56 56"/);
    assert.match(icon, /shape-rendering="crispEdges"/);
  }
});

test("every index entry leads to a section of the page", async () => {
  const html = await page();
  const targets = [...html.matchAll(/<a href="#([a-z-]+)"><b>/g)].map(([, id]) => id);
  assert.deepEqual(targets, ["how", "report", "install", "quick-start", "theming", "platforms"]);
  for (const id of targets) assert.ok(html.includes(` id="${id}"`), id);
});

test("the page follows the system theme", async () => {
  const html = await page();
  assert.match(html, /color-scheme: light dark/);
  assert.match(html, /@media \(prefers-color-scheme: dark\)/);
});

const REPORT = "https://edudar-dev.github.io/covane/";

test("the page loads nothing but itself and the published report", async () => {
  const html = await page();
  assert.doesNotMatch(html, /<script[^>]+src=|\ssrcset=|@import|url\(/);
  assert.deepEqual([...html.matchAll(/\ssrc="([^"]*)"/g)].map(([, src]) => src), [REPORT]);
  for (const [link] of html.matchAll(/<link [^>]*>/g)) assert.match(link, /href="data:/);
});

test("the preview loads the newest report as soon as the page does", async () => {
  const [frame] = (await page()).match(/<iframe [^>]*>/);
  assert.ok(frame.includes(`src="${REPORT}"`));
  assert.match(frame, /title="[^"]+"/);
  assert.doesNotMatch(frame, /loading="lazy"/);
});

test("Open latest leads to the newest report without the preview", async () => {
  const html = await page();
  assert.match(html, new RegExp(`<a class="latest" href="${REPORT}">Open latest`));
});

test("the preview expands and reduces from the keyboard, on wide screens", async () => {
  const html = await page();
  assert.match(html, /<input type="checkbox" id="expand" aria-label="Expanded report preview">/);
  assert.match(html, /<label for="expand">[\s\S]*?Expand[\s\S]*?Reduce[\s\S]*?<\/label>/);
  assert.match(html, /@media \(max-width: 57rem\) \{\s*\.expander \{ display: none; \}/);
});

// The text of each code block, as a reader copies it.
async function codeBlocks() {
  const blocks = (await page()).matchAll(/<pre[^>]*><code>([\s\S]*?)<\/code><\/pre>/g);
  return [...blocks].map(([, block]) => block.replaceAll(/<[^>]+>/g, "").replaceAll("&amp;", "&"));
}

test("the sections come in the order a new user needs them", async () => {
  const headings = [...(await page()).matchAll(/<h2>(.*?)<\/h2>/g)].map(([, text]) => text);
  assert.deepEqual(headings, [
    "How it works",
    "Report preview",
    "Install",
    "Quick start",
    "Theme a report",
    ".covane.json",
    "Supported targets",
    "Platform notes"
  ]);
});

test("theming covers .covane.json settings, covane colors, CLI options and the README link", async () => {
  const html = await page();
  const start = html.indexOf('<div class="row" id="theming">');
  const end = html.indexOf('<div class="row" id="platforms">');
  assert.ok(start >= 0 && end > start, "theming row sits before platforms");
  const section = html.slice(start, end);
  for (const token of [
    "hue",
    "light",
    "dark",
    "coverageThresholds",
    "icon",
    "covane colors",
    "--config",
    "--hue",
    "--icon",
    "--light-&lt;role&gt;",
    "--dark-&lt;role&gt;",
    'href="https://github.com/edudar-dev/covane#personalise-a-report"'
  ]) {
    assert.ok(section.includes(token), `theming section mentions ${token}`);
  }
  // Matches ReportColour.luminance and ReportAppearance.isReadable.
  const srgbLinearThreshold = 0.04045;
  const minimumLightPageLuminance = 0.90;
  const maximumLightLinkLuminance = 0.10;
  const maximumDarkPageLuminance = 0.025;
  const minimumDarkLinkLuminance = 0.50;
  const luminance = (hex) => {
    const channel = (shift) => {
      const c = ((parseInt(hex.slice(1), 16) >> shift) & 255) / 255;
      return c <= srgbLinearThreshold ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    };
    return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0);
  };
  const jsonBlocks = [...section.matchAll(/<pre[^>]*><code>(\{[\s\S]*?\})<\/code><\/pre>/g)]
    .map(([, block]) => block.replaceAll(/<[^>]+>/g, "").replaceAll("&quot;", '"'));
  assert.ok(jsonBlocks.length >= 1, "at least one .covane.json example is shown");
  for (const block of jsonBlocks) {
    const config = JSON.parse(block);
    assert.equal(typeof config.hue, "number");
    assert.ok(config.hue >= 0 && config.hue < 360);
    assert.equal(typeof config.coverageThresholds?.high, "number");
    assert.equal(typeof config.coverageThresholds?.medium, "number");
    assert.ok(config.coverageThresholds.medium >= 0);
    assert.ok(config.coverageThresholds.medium < config.coverageThresholds.high);
    assert.ok(config.coverageThresholds.high <= 100);
    assert.equal(typeof config.light, "object");
    assert.equal(typeof config.dark, "object");
    assert.equal(typeof config.icon, "string");
    if (config.light.page) assert.ok(luminance(config.light.page) >= minimumLightPageLuminance, "light.page readable");
    if (config.light.link) assert.ok(luminance(config.light.link) <= maximumLightLinkLuminance, "light.link readable");
    if (config.dark.page) assert.ok(luminance(config.dark.page) <= maximumDarkPageLuminance, "dark.page readable");
    if (config.dark.link) assert.ok(luminance(config.dark.link) >= minimumDarkLinkLuminance, "dark.link readable");
  }
});

for (const [method, command] of [
  ["Scripts", "curl -fsSL https://covane.edudar.dev/install.sh"],
  ["Homebrew", "brew install edudar-dev/covane/covane"],
  ["npm", "npm install -g @edudar.dev/covane"],
  ["uv", "uv tool install covane"],
  ["Archive", "sha256sum --ignore-missing -c SHA256SUMS.txt"]
]) {
  test(`the ${method} choice has its own instructions`, async () => {
    const html = await page();
    const start = html.indexOf(`>${method}</label>`);
    assert.ok(start >= 0, method);
    assert.ok(html.slice(start, html.indexOf("</div>", start)).includes(command));
  });
}

for (const [input, command] of [
  ["swiftpm", "covane --output build/site"],
  ["export", "covane --export coverage.json --sources src --output build/site"]
]) {
  test(`choosing ${input} switches both the example and Quick start`, async () => {
    const html = await page();
    const shown = [...html.matchAll(new RegExp(`data-input="${input}"`, "g"))];
    assert.equal(shown.length, 2);
    assert.ok(html.includes(`main:has(#input-${input}:not(:checked)) [data-input="${input}"]`));
    assert.ok((await codeBlocks()).some((block) => block.split("\n").includes(command)));
  });
}

for (const command of [
  "curl -fsSL https://covane.edudar.dev/install.sh | sh",
  "irm https://covane.edudar.dev/install.ps1 | iex",
  "brew install edudar-dev/covane/covane",
  "npm install -g @edudar.dev/covane",
  "uv tool install covane",
  "sha256sum --ignore-missing -c SHA256SUMS.txt",
  "shasum -a 256 --ignore-missing -c SHA256SUMS.txt",
  "swift test --enable-code-coverage\ncovane --output build/site",
  "python3 -m http.server -d build/site"
]) {
  test(`the page gives the command ${JSON.stringify(command)}`, async () => {
    assert.ok((await codeBlocks()).includes(command));
  });
}

test("the Linux platform note describes the static musl build", async () => {
  const html = await page();
  assert.match(html, /<b>Linux<\/b>\s+Statically linked with musl[\s\S]*?Alpine/);
  assert.doesNotMatch(html, /Alpine is not supported|no musl build/);
});

test("the CI workflow pins the same release as the README", async () => {
  const workflow = /edudar-dev\/covane\/\.github\/workflows\/swift\.yml@v[\d.]+/;
  const readme = readFileSync(new URL("../README.md", import.meta.url), "utf8");
  assert.equal((await page()).match(workflow)?.[0], readme.match(workflow)[0]);
});

test("every screenshot route serves its file in docs/images", async () => {
  for (const name of SCREENSHOTS) {
    assert.ok(existsSync(new URL("../docs/images/" + name, import.meta.url)), name);
    serveUpstream({ [`${IMAGES}/${name}`]: () => new Response("png") });
    const response = await get("/images/" + name);
    assert.equal(response.status, 200, name);
    assert.equal(response.headers.get("content-type"), "image/png");
    assert.equal(await response.text(), "png");
  }
});

test("an image that is not a screenshot answers 404", async () => {
  assert.equal((await get("/images/other.png")).status, 404);
});

test("a screenshot GitHub cannot serve answers 502", async () => {
  serveUpstream({ [`${IMAGES}/source.png`]: () => new Response("busy", { status: 503 }) });
  const response = await get("/images/source.png");
  assert.equal(response.status, 502);
  assert.equal(response.headers.get("cache-control"), "no-store");
});

test("an unknown path answers 404", async () => {
  assert.equal((await get("/nothing")).status, 404);
});

test("a method other than GET and HEAD answers 405", async () => {
  const request = new Request("https://covane.edudar.dev/", { method: "POST" });
  assert.equal((await worker.fetch(request)).status, 405);
});

test("an unreachable upstream answers 502", async () => {
  serveUpstream({});
  await assertFetchFailure(await get("/install.sh"));
});

test("a latest-release lookup without a redirect answers 502", async () => {
  serveUpstream({
    [`${DOWNLOADS}/latest/download/install.sh`]: () => new Response("busy", { status: 503 })
  });
  await assertFetchFailure(await get("/install.sh"));
});

test("a release without the installer answers 502", async () => {
  serveUpstream(latestRelease("install.sh", () => new Response("Not Found", { status: 404 })));
  await assertFetchFailure(await get("/install.sh"));
});

test("the banner floats trend lines over the landscape with a left fade and no bank cutout", async () => {
  const html = await page();
  assert.doesNotMatch(html, /class="bank"|\.bank\s*\{/);
  assert.match(html, /\.inlet\s*\{[^}]*mask-image:\s*linear-gradient\(to left,[^;]*32%[^;]*56%[^;]*76%[^;]*90%/);
  assert.match(html, /<\/svg>\s*<svg class="tracks inlet"/);
});

test("the served timeline synchronizes banner traces, resizes and respects reduced motion", async () => {
  const html = await page();
  assert.equal([...html.matchAll(/<svg class="tracks /g)].length, 1);
  assert.doesNotMatch(html, /class="tracks (port|return)/);
  assert.match(html, /class="lookout"/);
  assert.doesNotMatch(html, /class="edge peek"/);
  function element() {
    return { style: {}, children: [], append(child) { this.children.push(child); },
      replaceChildren() { this.children = []; }, getAnimations() { return this.frames ? [this] : []; },
      animate(frames) { this.frames = frames; return this; }, cancel() { delete this.frames; } };
  }
  const chartWidth = 400, chartHeight = 54, initialWidth = 1000, resizedWidth = 1200;
  const chart = Object.assign(element(), {
    classList: { contains: name => name === "inlet" },
    getBoundingClientRect: () => ({ left: 0, width: chartWidth, height: chartHeight })
  });
  const viewport = { clientWidth: initialWidth }, eyes = element();
  let resize;
  const motion = { matches: true, addEventListener(_, redraw) { this.redraw = redraw; } };
  const script = html.match(/<script>([\s\S]*?)<\/script>/);
  assert.ok(script, "landing page contains the timeline script");
  runInNewContext(script[1], {
    document: { documentElement: viewport, querySelectorAll: () => [chart],
      querySelector: () => Object.assign(eyes, { getBoundingClientRect: () => ({ left: 400, width: 100 }) }),
      createElementNS: element }, matchMedia: () => motion,
    ResizeObserver: class { observe() {} }, window: { addEventListener(_, redraw) { resize = redraw; } }
  });
  for (const width of [initialWidth, resizedWidth]) {
    viewport.clientWidth = width;
    resize();
    const [line, region] = chart.children.map(group => group.children[0]);
    assert.equal(line.startTime, 0);
    assert.equal(region.startTime, 0);
    const position = frame => [frame.offset, frame.transform.split(",")[0]];
    assert.deepEqual(line.frames.map(position), region.frames.map(position));
    assert.equal(line.frames[0].offset, 0);
    const bannerEnd = 0.5 * chartWidth / width;
    assert.equal(eyes.startTime, 0);
    assert.equal(eyes.frames[0].offset, 0);
    assert.equal(eyes.frames[1].offset, bannerEnd);
    assert.equal(eyes.frames[2].offset, bannerEnd + 0.04);
    assert.equal(eyes.frames[2].transform, "translate(0px,0px)");
    assert.equal(eyes.frames[3].transform, "translate(0px,0px)");
    for (const group of chart.children) {
      assert.doesNotMatch(group.innerHTML, /<path /);
      assert.equal([...group.innerHTML.matchAll(/<polyline /g)].length, 2);
      assert.match(group.innerHTML, /stroke-width="1\.45"/);
      const markers = [...group.innerHTML.matchAll(/<circle cx="[^"]+" cy="([^"]+)" r="([^"]+)"/g)];
      assert.ok(markers.length >= 11, "the chart samples the full illustrative history");
      for (const [, center, radius] of markers) {
        const y = Number(center), edge = Number(radius) + 1.45 / 2;
        assert.ok(y - edge >= 0 && y + edge <= chartHeight, "every marker fits inside the banner");
      }
    }
  }
  motion.matches = false;
  motion.redraw();
  assert.equal(eyes.frames, undefined);
  assert.equal(chart.children.length, 2);
  assert.ok(chart.children.every(group => group.innerHTML.includes("<circle") && !group.children.length));
});

test("wide-screen side gutters draw unique minimaps, 45-degree anchored connectors and staggered pulses", async () => {
  const html = await page();
  assert.match(html, /class="gutters" aria-hidden="true"/);
  assert.match(html, /\.gutter-left\s*\{[^}]*radial-gradient\(/);
  assert.match(html, /\.gutter-right\s*\{[^}]*radial-gradient\(/);
  assert.match(html, /\.gutter-left\s*\{[^}]*mask-image:\s*linear-gradient\(to left,[^;]*46%[^;]*68%[^;]*84%[^;]*96%/);
  assert.match(html, /\.gutter-right\s*\{[^}]*mask-image:\s*linear-gradient\(to right,[^;]*46%[^;]*68%[^;]*84%[^;]*96%/);
  assert.match(html, /\.connector-nodes\s*\{[^}]*filter:\s*drop-shadow\(/);
  const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(([, code]) => code);
  assert.equal(scripts.length, 2);
  function element() {
    return { style: {}, children: [], attrs: {},
      setAttribute(name, value) { this.attrs[name] = String(value); },
      append(...nodes) { this.children.push(...nodes); },
      replaceChildren() { this.children = []; },
      animate(frames, options) { this.frames = frames; this.options = options; return this; } };
  }
  let gutterWidth = 280;
  const frameHeight = 2000;
  let rowOffsets = [320, 760, 1180, 1680];
  const left = Object.assign(element(), {
    classList: { contains: name => name === "gutter-left" },
    getBoundingClientRect: () => ({ top: 0, left: 0, width: gutterWidth, height: frameHeight })
  });
  const right = Object.assign(element(), {
    classList: { contains: name => name === "gutter-right" },
    getBoundingClientRect: () => ({ top: 0, left: 1480, width: gutterWidth, height: frameHeight })
  });
  const frame = { getBoundingClientRect: () => ({ top: 0, height: frameHeight }) };
  const rows = () => rowOffsets.map((top, i) => {
    const height = i === rowOffsets.length - 1 ? 180 : 380;
    return { getBoundingClientRect: () => ({ top, bottom: top + height, height }) };
  });
  let observeCallback;
  const motion = { matches: true, addEventListener(_, redraw) { this.redraw = redraw; } };
  runInNewContext(scripts[1], {
    document: {
      querySelector: selector => selector === ".frame" ? frame : selector === ".gutter-left" ? left
        : selector === ".gutter-right" ? right : {},
      querySelectorAll: selector => selector === ".row" ? rows() : [],
      createElementNS: element
    },
    matchMedia: () => motion,
    ResizeObserver: class { constructor(cb) { observeCallback = cb; } observe() {} },
    window: { addEventListener() {} }
  });
  function assertPulseConcurrency() {
    const bannerPeriod = 12000, travelDuration = 3120, maxConcurrentPulses = 2;
    const pulses = [left, right].flatMap(svg => svg.children.filter(child => child.frames));
    const duration = pulses[0].options.duration;
    assert.equal(duration % bannerPeriod, 0, "the gutter cycle stays aligned with the banner period");
    const windows = pulses.map(pulse => {
      assert.equal(pulse.options.duration, duration, "both sides share one cycle");
      const first = pulse.frames.findIndex(frame => frame.opacity > 0);
      const last = pulse.frames.findLastIndex(frame => frame.opacity > 0);
      const start = pulse.frames[first - 1].offset, end = pulse.frames[last + 1].offset;
      assert.equal(Math.round((end - start) * duration), travelDuration, "pulses retain their travel time");
      return [start, end];
    });
    for (const [start] of windows) {
      const active = windows.filter(([begin, end]) => begin <= start && start < end);
      assert.ok(active.length <= maxConcurrentPulses, "no more than two gutter pulses are visible at once");
    }
  }
  for (const [side, svg, rootX, outward] of [["left", left, gutterWidth - 10, -1], ["right", right, 10, 1]]) {
    const markup = svg.children.map(child => child.innerHTML || "").join("\n");
    const minimapGroups = [...markup.matchAll(/<g class="minimap" opacity="([^"]+)"/g)];
    assert.equal(minimapGroups.length, 5, `${side} gutter renders 5 unique depth-tiered minimap groups`);
    assert.match(markup, /stroke-width="0\.95" stroke-linecap="round" stroke-linejoin="round"/);
    assert.match(markup, /class="connector-nodes"/);
    assert.match(markup, /r="2\.25"/);
    assert.match(markup, /r="0\.85"/);
    assert.match(markup, /r="2\.2"/);
    assert.match(markup, /r="0\.9"/);
    const polylines = [...markup.matchAll(/<polyline[^>]*points="([^"]+)"/g)].map(([, pts]) =>
      pts.trim().split(/\s+/).map(pair => pair.split(",").map(Number)));
    assert.ok(polylines.length >= 4, `${side} gutter has multiple routed connectors`);
    for (const pts of polylines) {
      assert.ok(pts.length >= 2);
      for (let i = 1; i < pts.length; i++) {
        const dx = Math.abs(pts[i][0] - pts[i - 1][0]);
        const dy = Math.abs(pts[i][1] - pts[i - 1][1]);
        assert.ok(dx < 0.05 || dy < 0.05 || Math.abs(dx - dy) < 0.05,
          `${side} segment must be 0/45/90 deg, got dx=${dx}, dy=${dy}`);
      }
    }
    const anchored = polylines.filter(pts => Math.abs(pts[0][0] - rootX) < 0.05);
    assert.ok(anchored.length >= 4, `${side} connectors anchor with a breathing gap at x=${rootX}`);
    for (const pts of anchored) {
      assert.ok((pts[1][0] - pts[0][0]) * outward > 0.5,
        `${side} anchored line must lead outward from content instead of vertically treading the edge`);
    }
    const rects = [...markup.matchAll(/<rect [^>]*y="([^"]+)"[^>]*height="([^"]+)"[^>]*>/g)];
    assert.ok(rects.length >= 40, `${side} gutter renders multi-line code minimaps`);
    for (const [, y, h] of rects) {
      assert.ok(Number(y) >= 0 && Number(y) + Number(h) <= frameHeight,
        `${side} minimap rect stays inside frameHeight`);
    }
    const pulses = svg.children.filter(child => child.frames);
    assert.equal(pulses.length, polylines.length, `${side} has one staggered pulse per branch`);
    for (const pulse of pulses) {
      assert.equal(pulse.startTime, 0);
      assert.equal(pulse.frames[0].opacity, 0);
      assert.equal(pulse.frames.at(-1).opacity, 0);
      assert.ok(pulse.frames.some(frame => frame.opacity >= 0.55),
        `${side} every branch, including straight wires, has a visible pulse`);
    }
  }
  assertPulseConcurrency();
  gutterWidth = 688;
  observeCallback();
  assertPulseConcurrency();
  const beforeLeft = left.children[0].innerHTML;
  rowOffsets = [320, 960, 1380, 1740];
  observeCallback();
  assert.notEqual(left.children[0].innerHTML, beforeLeft, "resize re-anchors gutters to updated row positions");
  gutterWidth = 80;
  observeCallback();
  assertPulseConcurrency();
  const narrowPolylines = [...left.children[0].innerHTML.matchAll(/<polyline[^>]*points="([^"]+)"/g)]
    .map(([, pts]) => pts.trim().split(/\s+/).map(pair => pair.split(",").map(Number)));
  const narrowAnchored = narrowPolylines.filter(pts => Math.abs(pts[0][0] - (gutterWidth - 10)) < 0.05);
  assert.ok(narrowAnchored.length >= 4, "narrow left gutter still anchors connectors cleanly");
  for (const pts of narrowAnchored) {
    assert.ok(pts[1][0] < pts[0][0] - 0.5, "narrow gutter lines lead outward away from content");
  }
  motion.matches = false;
  motion.redraw();
  assert.equal(left.children.filter(child => child.frames).length, 0);
  assert.equal(right.children.filter(child => child.frames).length, 0);
});

const toolPage = (parts) => edition({
  name: "Example", hue: 100, tagline: "A tool", description: "Does things.",
  icon: '<svg class="icon"></svg>', links: '<a href="/docs">Docs</a>',
  index: [["first", "First"], ["second", "Second"]], imprint: "CLI",
  rows: [
    { content: '<section id="first">One</section>' },
    { id: "second", content: "<section>Two</section>" }
  ],
  footer: "A license", ...parts
});

test("an edition lays out another tool's content in its own hue", () => {
  const html = toolPage();
  assert.match(html, /<h1>Example<\/h1>/);
  assert.match(html, /--hue: 100;/);
  assert.ok(html.includes('<div class="row" id="second">'));
  assert.doesNotMatch(html, /covane|rolane|undefined|<script/);
});

test("an edition's index numbers its sections", () => {
  const html = toolPage();
  assert.ok(html.includes('<a href="#first"><b>01</b> First</a>'));
  assert.ok(html.includes('<a href="#second"><b>02</b> Second</a>'));
});

test("an edition accepts a site-specific banner", () => {
  const html = toolPage({ banner: '<div class="example-banner">A scene</div>' });
  assert.match(html, /<div class="example-banner">A scene<\/div>/);
});

test("how it works shows the export, covane and the history it builds", async () => {
  const html = await page();
  const flow = html.slice(html.indexOf('<div class="flow">'), html.indexOf('<div data-input='));
  const steps = [...flow.matchAll(/<strong>(.*?)<\/strong>/g)].map(([, name]) => name);
  assert.deepEqual(steps, ["llvm-cov", "covane", "History"]);
  assert.equal([...flow.matchAll(/<svg /g)].length, steps.length);
});

for (const [label, destination] of [
  ["Git", "--pages-ref covane-data"],
  ["Local", "--output build/pages"],
  ["S3", "--output s3://my-bucket/covane"],
  ["GCS", "--output gs://my-bucket/covane"],
  ["R2", "--output https://ACCOUNT_ID.r2.cloudflarestorage.com/my-bucket/covane"],
  ["Azure", "--output wasbs://reports@myaccount.blob.core.windows.net/covane"]
]) {
  test(`the ${label} history choice publishes there`, async () => {
    const html = await page();
    const start = html.indexOf(`>${label}</label>`);
    assert.ok(start >= 0, label);
    const panel = html.slice(start, html.indexOf("</div>", start)).replaceAll(/<\/?span>/g, "");
    assert.ok(panel.includes(`<code>covane publish --site build/site ${destination}</code>`));
  });
}

const deployConfig = () =>
  JSON.parse(readFileSync(new URL("./wrangler.json", import.meta.url), "utf8"));

test("the deploy config names the live Worker and its entry module", () => {
  const config = deployConfig();
  assert.equal(config.name, "covane-site");
  assert.ok(existsSync(new URL("./" + config.main, import.meta.url)), config.main);
});

test("the deploy config serves production from its own domain only", () => {
  const config = deployConfig();
  assert.deepEqual(config.routes, [{ pattern: "covane.edudar.dev", custom_domain: true }]);
  assert.equal(config.workers_dev, false);
});

test("the deploy config lets pull requests get a preview on workers.dev", () => {
  const config = deployConfig();
  assert.equal(config.preview_urls, true);
  assert.equal(typeof config.previews, "object");
  assert.notEqual(config.previews, null);
});

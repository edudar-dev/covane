// The rounded icon in the brand files, inline so that the page needs no other file.
const ICON = `<svg class="icon" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" aria-hidden="true">
<rect width="64" height="64" rx="10" fill="#193043" />
<rect x="12" y="0" width="6" height="64" fill="#304556" />
<rect x="12" y="10" width="6" height="20" fill="#7DB1DD" />
<rect x="12" y="46" width="6" height="8" fill="#7DB1DD" />
<rect x="22" y="10" width="30" height="8" fill="#E6ECF1" />
<rect x="28" y="22" width="18" height="8" fill="#E6ECF1" />
<rect x="28" y="34" width="12" height="8" fill="#E6ECF1" />
<rect x="22" y="46" width="24" height="8" fill="#E6ECF1" />
</svg>`;

const HTML = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>covane: coverage reports from llvm-cov exports</title>
<meta name="description" content="Turn llvm-cov export JSON into a static HTML coverage report and a Markdown CI summary for SwiftPM, Xcode, clang C and C++, and Rust.">
<link rel="icon" href="data:image/svg+xml,${encodeURIComponent(ICON)}">
<style>
:root {
  color-scheme: light dark;
  --page: oklch(97.5% 0.010 245);
  --surface: oklch(100% 0 245);
  --code: oklch(94% 0.014 245);
  --border: oklch(87% 0.016 245);
  --text: oklch(22% 0.020 245);
  --muted: oklch(48% 0.020 245);
  --link: oklch(45% 0.115 245);
  --tile-rim: transparent;
}
@media (prefers-color-scheme: dark) {
  :root {
    --page: oklch(15% 0.014 245);
    --surface: oklch(20% 0.016 245);
    --code: oklch(12% 0.012 245);
    --border: oklch(29% 0.020 245);
    --text: oklch(93% 0.010 245);
    --muted: oklch(68% 0.018 245);
    --link: oklch(76% 0.095 245);
    --tile-rim: oklch(100% 0 0 / 0.14);
  }
}
* { box-sizing: border-box; }
body { margin: 0; background: var(--page); color: var(--text); line-height: 1.6;
  font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; }
main { max-width: 780px; margin: 0 auto; padding: 2.5rem 1rem 3rem; }
a { color: var(--link); }
header { display: flex; align-items: center; gap: 1rem; }
h1 { margin: 0; font-size: 2.4rem; line-height: 1.1; }
header p { margin: 0.25rem 0 0; color: var(--muted); }
h2 { margin: 0 0 0.75rem; font-size: 1.15rem; }
h3 { margin: 1rem 0 0.35rem; font-size: 0.95rem; }
h2 + h3 { margin-top: 0; }
nav { display: flex; flex-wrap: wrap; gap: 1.25rem; margin-bottom: 1.5rem; font-weight: 600; }
section { background: var(--surface); border: 1px solid var(--border); border-radius: 12px;
  padding: 1.15rem; margin-bottom: 1rem; }
section > :last-child { margin-bottom: 0; }
pre, code { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }
code { font-size: 0.88em; overflow-wrap: anywhere; }
pre { margin: 0 0 0.65rem; padding: 0.8rem 0.9rem; background: var(--code); border: 1px solid var(--border);
  border-radius: 8px; white-space: pre-wrap; overflow-wrap: anywhere; font-size: 0.84rem; }
pre code { font-size: inherit; }
ul { margin: 0; padding-left: 1.2rem; }
.icon { display: block; flex: none; width: 4rem; height: 4rem; border-radius: 15.625%;
  box-shadow: 0 0 0 1px var(--tile-rim); }
footer { color: var(--muted); font-size: 0.85rem; }
/* Keeps an installer URL on one line on a phone. */
@media (max-width: 420px) {
  main { padding-inline: 0.75rem; }
  section { padding: 0.9rem; }
  pre { padding: 0.7rem 0.6rem; font-size: 0.77rem; }
}
</style>
</head>
<body>
<main>
<header>
${ICON}
<div>
<h1>covane</h1>
<p>Coverage reports from llvm-cov exports</p>
</div>
</header>
<p>covane turns the JSON from <code>llvm-cov export</code> into a static HTML report and a
Markdown summary for CI job pages, so you can see which code never ran and how that changes
from commit to commit, without a coverage service. It works for SwiftPM and Xcode projects,
clang C and C++, and Rust through <code>cargo llvm-cov</code>.</p>
<nav>
<a href="https://github.com/edudar-dev/covane">GitHub</a>
<a href="https://github.com/edudar-dev/covane/releases">Releases</a>
<a href="https://github.com/edudar-dev/covane#readme">Documentation</a>
<a href="https://edudar-dev.github.io/covane/">Live report</a>
</nav>

<section>
<h2>Install</h2>
<pre><code>curl -fsSL https://covane.edudar.dev/install.sh | sh</code></pre>
<pre><code>brew install edudar-dev/covane/covane</code></pre>
<pre><code>npm install -g @edudar.dev/covane</code></pre>
<pre><code>pip install covane</code></pre>
</section>
<section>
<h3>Coverage &amp; Trends</h3>
<p>Line, region, branch, and MC/DC condition coverage cards with baseline deltas and sparkline trends.</p>
<h3>Source &amp; Minimap</h3>
<p>Gutter stripes, hit counts, underlined never-run regions, miss minimap, and keyboard navigation.</p>
<h3>Tests &amp; History</h3>
<p>Labelled JUnit XML test results, multi-commit history charts, light/dark themes, and relative-path output.</p>
</section>
<section>
<h2>Supported Targets</h2>
<ul>
<li>macos-arm64 (Apple silicon)</li>
<li>macos-x64 (Intel)</li>
<li>linux-x64</li>
<li>linux-arm64</li>
<li>windows-x64</li>
<li>macOS 12+ universal binary</li>
</ul>
</section>

<footer>Apache-2.0 license. <a href="https://github.com/edudar-dev/covane">edudar-dev/covane</a></footer>
</main>
</body>
</html>
`;
const RELEASES = "https://github.com/edudar-dev/covane/releases";
const CACHE = { cacheTtl: 300, cacheEverything: true };

// GitHub redirects "latest/download" to the tagged asset without using the rate-limited
// REST API. The redirect is read rather than followed because only it names the tag.
async function fetchLatestAsset(filename) {
  const latest = await fetch(RELEASES + "/latest/download/" + filename, { redirect: "manual", cf: CACHE });
  const location = latest.headers.get("location") || "";
  const tag = location.match(/\/releases\/download\/([^/]+)\//);
  if (!tag) throw new Error("no release redirect, status " + latest.status);
  const res = await fetch(location, { cf: CACHE });
  if (!res.ok) throw new Error(tag[1] + " asset status " + res.status);
  return { tag: tag[1], body: await res.text() };
}

async function proxyInstaller(filename) {
  let asset;
  try {
    asset = await fetchLatestAsset(filename);
  } catch (error) {
    console.error("installer fetch failed: " + filename, error);
    return new Response("Could not fetch " + filename + " from GitHub releases.\n", {
      status: 502,
      headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" }
    });
  }
  return new Response(asset.body, {
    status: 200,
    headers: {
      "content-type": "text/plain; charset=utf-8",
      "cache-control": "public, max-age=300",
      "x-covane-release": asset.tag
    }
  });
}

export default {
  async fetch(request) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("Method Not Allowed", { status: 405 });
    }
    const url = new URL(request.url);
    if (url.pathname === "/" || url.pathname === "/index.html") {
      return new Response(HTML, {
        status: 200,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "cache-control": "public, max-age=300"
        }
      });
    }
    if (url.pathname === "/install.sh") {
      return proxyInstaller("install.sh");
    }
    if (url.pathname === "/install.ps1") {
      return proxyInstaller("install.ps1");
    }
    return new Response("Not Found", { status: 404 });
  }
};
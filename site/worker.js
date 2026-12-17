// The shapes of assets/icons/covane.svg, inline so that the page needs no other file.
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
h3 + p { margin-top: 0; }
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
<<<<<<< HEAD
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
<h2>What you get</h2>
<h3>Coverage page</h3>
<p>Line and region coverage side by side, with baseline changes, trend lines and a tree of
files. Branch and MC/DC condition columns appear when the export has that data.</p>
<h3>Source pages</h3>
<p>Hit counts, a gutter stripe per line, never-run regions highlighted, a minimap of misses
and <code>n</code> / <code>p</code> to jump between them.</p>
<h3>Tests</h3>
<p>JUnit XML results in labelled groups, with failures and their messages.</p>
<h3>History</h3>
<p>Coverage and test results across commits, on a branch or bucket you own.</p>
<h3>CI publishing</h3>
<p>A Markdown summary on the job page, and a GitHub Action and reusable workflows that
publish the report.</p>
</section>

<section>
<h2>Install</h2>
<h3>macOS and Linux</h3>
<pre><code>curl -fsSL https://covane.edudar.dev/install.sh | sh</code></pre>
<h3>Windows (PowerShell)</h3>
<pre><code>irm https://covane.edudar.dev/install.ps1 | iex</code></pre>
<p>The installers put the latest release's binary in place after checking it against the
release's <code>SHA256SUMS.txt</code>. <code>install.sh</code> installs to
<code>~/.local/bin</code> and says so if that is not on your <code>PATH</code>;
<code>install.ps1</code> installs to <code>%LOCALAPPDATA%\\covane\\bin</code> and adds it to
your user <code>PATH</code>. Set <code>COVANE_INSTALL_DIR</code> to install elsewhere, or
<code>COVANE_VERSION</code> to pick a release.</p>
<h3>Homebrew (macOS and Linux)</h3>
<pre><code>brew install edudar-dev/covane/covane</code></pre>
<p>Installs the release binary from covane's own tap, after checking its SHA-256. Homebrew
may ask you to confirm that it should trust the tap.</p>
<h3>npm (all supported targets)</h3>
<pre><code>npm install -g @edudar.dev/covane</code></pre>
<p>Needs Node.js 18 or newer. Installs a small launcher and, from its own package, the
release binary for your platform; npm checks each package's integrity hash.</p>
<h3>uv, from PyPI (all supported targets)</h3>
<pre><code>uv tool install covane</code></pre>
<p>Installs <code>covane</code> in its own environment from the wheel for your platform;
<code>uv</code> checks the hash that PyPI lists.</p>
<h3>Release archive</h3>
<p>Or download the archive for your platform and <code>SHA256SUMS.txt</code> from the
<a href="https://github.com/edudar-dev/covane/releases/latest">latest release</a> into one
folder, run the check below there, unpack the archive and put <code>covane</code> on your
<code>PATH</code>.</p>
<h3>Check on Linux (GNU coreutils)</h3>
<pre><code>sha256sum --ignore-missing -c SHA256SUMS.txt</code></pre>
<h3>Check on macOS</h3>
<pre><code>shasum -a 256 --ignore-missing -c SHA256SUMS.txt</code></pre>
<h3>Check on Windows</h3>
<p>Compare this hash with the archive's line in <code>SHA256SUMS.txt</code>.</p>
<pre><code>Get-FileHash covane-*-windows-x64.zip</code></pre>
</section>

<section>
<h2>Quick start</h2>
<p>In a SwiftPM package, run the tests with coverage, then covane:</p>
<pre><code>swift test --enable-code-coverage
covane --output build/site</code></pre>
<p>For other projects, make the export with <code>llvm-cov export</code> and name it, along
with the folder of sources:</p>
<pre><code>covane --export coverage.json --sources src --output build/site</code></pre>
<p>Serve the report and open <code>http://localhost:8000</code>:</p>
<pre><code>python3 -m http.server -d build/site</code></pre>
<h3>Publish from CI</h3>
<p>For a SwiftPM package on GitHub, set the repository's Pages source to GitHub Actions and
add this as <code>.github/workflows/ci.yml</code>:</p>
<pre><code>on: { push: { branches: [main] }, pull_request: {} }
jobs:
  ci:
    uses: edudar-dev/covane/.github/workflows/swift.yml@v0.10.0
    permissions: { contents: write, pages: write, id-token: write }</code></pre>
<p>It builds and tests, writes the report, and publishes it on pushes to the default branch.
The <a href="https://github.com/edudar-dev/covane#use-in-ci">README</a> covers other
projects and places to publish. Run <code>covane --help</code> for every option.</p>
</section>

<section>
<h2>Supported targets</h2>
<ul>
<li><code>macos-arm64</code> (Apple silicon) and <code>macos-x64</code> (Intel), macOS 12 or
later</li>
<li><code>linux-x64</code> and <code>linux-arm64</code>, glibc 2.38 or later</li>
<li><code>windows-x64</code></li>
</ul>
</section>

<section>
<h2>Platform notes</h2>
<h3>All platforms</h3>
<p>Without <code>--export</code>, covane runs <code>swift</code> and <code>llvm-cov</code>
from your toolchain. Publishing to a Git branch needs <code>git</code>.</p>
<h3>macOS</h3>
<p>The binaries are not notarized: if a browser downloaded the archive and Gatekeeper blocks
<code>covane</code>, run <code>xattr -d com.apple.quarantine covane</code>.</p>
<h3>Linux</h3>
<p>The Swift libraries are linked in, but glibc 2.38 and a matching <code>libstdc++</code>
are needed, as in Ubuntu 24.04. There is no musl build, so Alpine is not supported.</p>
<h3>Windows</h3>
<p>Needs the
<a href="https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist">Microsoft
Visual C++ Redistributable</a>.</p>
</section>

<footer>Apache-2.0 license. <a href="https://github.com/edudar-dev/covane">edudar-dev/covane</a></footer>
</main>
=======
  <main class="wrap">
    <span class="badge">Apache-2.0 &bull; macOS 12+ &bull; Swift</span>
    <h1>covane</h1>
    <p class="lead">Static HTML coverage reports and Markdown CI summaries from <code>llvm-cov export</code> JSON. Built for SwiftPM, Xcode, clang C/C++, and Rust.</p>
    <div class="actions">
      <a class="btn primary" href="https://github.com/edudar-dev/covane">View on GitHub</a>
      <a class="btn" href="https://edudar-dev.github.io/covane/tests/">Live Report</a>
      <a class="btn" href="https://github.com/edudar-dev/covane/releases">Releases</a>
    </div>
    <section class="card">
      <h2>Install</h2>
      <pre><code>curl -fsSL https://covane.edudar.dev/install.sh | sh</code></pre>
      <pre><code>brew install edudar-dev/covane/covane</code></pre>
      <pre><code>npm install -g @edudar.dev/covane</code></pre>
      <pre><code>pip install covane</code></pre>
    </section>
    <section class="grid">
      <div class="feat">
        <h3>Coverage &amp; Trends</h3>
        <p>Line, region, branch, and MC/DC condition coverage cards with baseline deltas and sparkline trends.</p>
      </div>
      <div class="feat">
        <h3>Source &amp; Minimap</h3>
        <p>Gutter stripes, hit counts, underlined never-run regions, miss minimap, and keyboard navigation.</p>
      </div>
      <div class="feat">
        <h3>Tests &amp; History</h3>
        <p>Labelled JUnit XML test results, multi-commit history charts, light/dark themes, and relative-path output.</p>
      </div>
    </section>
    <section class="card">
      <h2>Supported Targets</h2>
      <div class="targets">
        <span class="pill">macos-arm64 (Apple silicon)</span>
        <span class="pill">macos-x64 (Intel)</span>
        <span class="pill">linux-x64</span>
        <span class="pill">linux-arm64</span>
        <span class="pill">windows-x64</span>
        <span class="pill opt">macOS 12+ universal binary</span>
      </div>
    </section>
    <footer>
      <span>covane.edudar.dev</span>
      <span><a href="https://github.com/edudar-dev/covane">edudar-dev/covane</a></span>
    </footer>
  </main>
>>>>>>> origin/main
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
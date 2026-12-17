const HTML = `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Covane — Static HTML coverage reports from llvm-cov exports</title>
  <meta name="description" content="Turn llvm-cov export JSON into a static HTML coverage report and Markdown CI summary for SwiftPM, Xcode, clang C/C++, and Rust.">
  <style>
    :root {
      --bg: #0b0e14;
      --surface: #121722;
      --surface-2: #171e2c;
      --border: #242d3d;
      --text: #e6edf3;
      --muted: #8b949e;
      --accent: #58a6ff;
      --accent-soft: rgba(88, 166, 255, 0.12);
      --green: #3fb950;
      --mono: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace;
      --sans: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
    }
    * { box-sizing: border-box; }
    body {
      margin: 0;
      background: radial-gradient(1200px 600px at 50% -10%, rgba(88, 166, 255, 0.12), transparent), var(--bg);
      color: var(--text);
      font-family: var(--sans);
      line-height: 1.6;
      -webkit-font-smoothing: antialiased;
    }
    .wrap { max-width: 900px; margin: 0 auto; padding: 3.5rem 1.25rem 4rem; }
    .badge {
      display: inline-flex; align-items: center; gap: 0.45rem;
      padding: 0.25rem 0.7rem; border-radius: 999px;
      background: var(--accent-soft); border: 1px solid rgba(88, 166, 255, 0.28);
      color: var(--accent); font-size: 0.8rem; font-weight: 600; letter-spacing: 0.02em;
    }
    h1 { font-size: clamp(2.1rem, 4.5vw, 3rem); line-height: 1.15; margin: 0.9rem 0 0.75rem; letter-spacing: -0.02em; }
    .lead { color: var(--muted); font-size: 1.1rem; max-width: 68ch; margin: 0 0 1.75rem; }
    .actions { display: flex; flex-wrap: wrap; gap: 0.75rem; margin-bottom: 2.5rem; }
    .btn {
      display: inline-flex; align-items: center; gap: 0.45rem;
      padding: 0.6rem 1.05rem; border-radius: 8px; font-weight: 600; font-size: 0.92rem;
      text-decoration: none; border: 1px solid var(--border); background: var(--surface); color: var(--text);
    }
    .btn.primary { background: var(--accent); color: #08111e; border-color: var(--accent); }
    .btn:hover { filter: brightness(1.08); }
    .card {
      background: var(--surface); border: 1px solid var(--border); border-radius: 12px;
      padding: 1.25rem 1.35rem; margin-bottom: 1.25rem;
    }
    h2 { font-size: 1.05rem; margin: 0 0 0.75rem; color: var(--text); }
    pre {
      margin: 0; padding: 0.85rem 1rem; border-radius: 8px; overflow-x: auto;
      background: var(--surface-2); border: 1px solid var(--border);
      font-family: var(--mono); font-size: 0.86rem; color: #dbe7f3;
    }
    pre + pre { margin-top: 0.65rem; }
    .grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 1rem; margin-bottom: 1.25rem; }
    .feat { background: var(--surface); border: 1px solid var(--border); border-radius: 12px; padding: 1.1rem 1.2rem; }
    .feat h3 { margin: 0 0 0.35rem; font-size: 0.96rem; color: var(--text); }
    .feat p { margin: 0; font-size: 0.88rem; color: var(--muted); }
    .targets { display: flex; flex-wrap: wrap; gap: 0.5rem; }
    .pill {
      font-family: var(--mono); font-size: 0.8rem; padding: 0.25rem 0.6rem;
      border-radius: 6px; background: var(--surface-2); border: 1px solid var(--border); color: var(--text);
    }
    .pill.opt { color: var(--muted); }
    footer { margin-top: 2.5rem; color: var(--muted); font-size: 0.85rem; display: flex; flex-wrap: wrap; justify-content: space-between; gap: 0.75rem; }
    footer a { color: var(--accent); text-decoration: none; }
  </style>
</head>
<body>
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
</body>
</html>`;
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
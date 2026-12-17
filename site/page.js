// The landing page's own copy, theme and pickers, laid out by the shared edition.

import { edition } from "./edition.js";
import { mascot } from "./mascot.js";

const REPOSITORY = "https://github.com/edudar-dev/covane";
const HUE = 245;

// The shapes of assets/icons/covane.svg and covane-mono.svg, inline so that the page
// needs no other file.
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
const MONO_MARK = `<svg class="mark" viewBox="0 0 64 64" fill="currentColor" aria-hidden="true">
<rect x="4" y="4" width="8" height="26" />
<rect x="4" y="50" width="8" height="10" />
<rect x="18" y="4" width="42" height="10" />
<rect x="26" y="19.3" width="26" height="10" />
<rect x="26" y="34.7" width="18" height="10" />
<rect x="18" y="50" width="34" height="10" />
</svg>`;

const LINKS = `
<a href="${REPOSITORY}#readme">Docs</a>
<a href="${REPOSITORY}/releases">Releases</a>
<a href="${REPOSITORY}">
<svg width="19" height="19" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
<path d="M12 0a12 12 0 0 0-3.8 23.4c.6.1.8-.3.8-.6v-2.3c-3.34.72-4.04-1.42-4.04-1.42-.55-1.39-1.34-1.76-1.34-1.76-1.09-.74.08-.73.08-.73 1.21.08 1.84 1.24 1.84 1.24 1.07 1.83 2.81 1.3 3.5.99.1-.78.41-1.31.76-1.61-2.67-.3-5.47-1.33-5.47-5.93 0-1.31.47-2.38 1.24-3.22-.12-.3-.54-1.52.12-3.18 0 0 1.01-.32 3.3 1.23a11.5 11.5 0 0 1 6.01 0c2.29-1.55 3.3-1.23 3.3-1.23.66 1.66.24 2.88.12 3.18a4.63 4.63 0 0 1 1.24 3.22c0 4.61-2.81 5.62-5.48 5.92.43.37.81 1.1.81 2.22v3.38c0 .32.22.71.83.59A12 12 0 0 0 12 0Z"/>
</svg>GitHub</a>`;

// The ways of giving covane its coverage; one choice switches every example that has them.
const INPUTS = [
  { id: "swiftpm", label: "SwiftPM", command: "--output build/site" },
  { id: "export", label: "LLVM export",
    command: "--export coverage.json --sources src --output build/site" }
];

const example = ({ id, label, command }) => `<div data-input="${id}">
<span class="caption">Example · ${label}</span>
<pre><code><span>covane</span> ${command}</code></pre>
</div>`;

const HOW = `<section id="how">
<h2>How it works</h2>
<p>covane turns the JSON from <code>llvm-cov export</code> into a static HTML report and a
Markdown summary for CI job pages, so you can see which code never ran and how that changes
from commit to commit, without a coverage service. It works for SwiftPM and Xcode projects,
clang C and C++, and Rust through <code>cargo llvm-cov</code>.</p>
${INPUTS.map(example).join("\n")}
</section>`;

const REPORT = `<section id="report">
<h2>Report preview</h2>
<div class="shots">
<figure class="wide" style="--aspect: 1.22"><a href="/images/coverage-light.png"><picture>
<source media="(prefers-color-scheme: dark)" srcset="/images/coverage-dark.png">
<img src="/images/coverage-light.png" width="1650" height="1350" loading="lazy"
  alt="Coverage page: line and region cards with trend lines, above a table of files">
</picture></a></figure>
<figure class="phone" style="--aspect: 0.5"><a href="/images/phone-coverage.png"><img src="/images/phone-coverage.png" width="780" height="1560" loading="lazy"
  alt="Coverage page on a phone: coverage cards above the list of modules"></a></figure>
</div>
<div class="shots">
<figure class="wide" style="--aspect: 1.45"><a href="/images/source.png"><img src="/images/source.png" width="1024" height="707" loading="lazy"
  alt="Source page with hit counts, gutter stripes and highlighted never-run regions"></a></figure>
<figure class="phone" style="--aspect: 0.5"><a href="/images/phone-source.png"><img src="/images/phone-source.png" width="780" height="1560" loading="lazy"
  alt="Source page on a phone, dark theme, with hit counts and gutter stripes"></a></figure>
</div>
<figure><a href="/images/tests.png"><img src="/images/tests.png" width="1650" height="960" loading="lazy"
  alt="Tests page with totals for each group and one suite folded out"></a></figure>
<figure><a href="/images/history.png"><img src="/images/history.png" width="1650" height="870" loading="lazy"
  alt="History page: a chart of line and region coverage above a table of commits"></a></figure>
<p><a href="https://edudar-dev.github.io/covane/">Live report</a></p>
</section>`;

const INSTALL = `<section id="install">
<h2>Install</h2>
<div class="methods" role="group" aria-label="Installation method">
<input type="radio" name="method" id="scripts" checked><label for="scripts">Scripts</label>
<div>
<h3>macOS and Linux</h3>
<pre><code>curl -fsSL https://covane.edudar.dev/install.sh | sh</code></pre>
<h3>Windows (PowerShell)</h3>
<pre><code>irm https://covane.edudar.dev/install.ps1 | iex</code></pre>
<details>
<summary>Install locations and verification</summary>
<p>The installers put the latest release's binary in place after checking it against the
release's <code>SHA256SUMS.txt</code>. <code>install.sh</code> installs to
<code>~/.local/bin</code> and says so if that is not on your <code>PATH</code>;
<code>install.ps1</code> installs to <code>%LOCALAPPDATA%\\covane\\bin</code> and adds it to
your user <code>PATH</code>. Set <code>COVANE_INSTALL_DIR</code> to install elsewhere, or
<code>COVANE_VERSION</code> to pick a release.</p>
</details>
</div>
<input type="radio" name="method" id="homebrew"><label for="homebrew">Homebrew</label>
<div>
<h3>Homebrew (macOS and Linux)</h3>
<pre><code>brew install edudar-dev/covane/covane</code></pre>
<p>Installs the release binary from covane's own tap, after checking its SHA-256. Homebrew
may ask you to confirm that it should trust the tap.</p>
</div>
<input type="radio" name="method" id="npm"><label for="npm">npm</label>
<div>
<h3>npm (all supported targets)</h3>
<pre><code>npm install -g @edudar.dev/covane</code></pre>
<p>Needs Node.js 18 or newer. Installs a small launcher and, from its own package, the
release binary for your platform; npm checks each package's integrity hash.</p>
</div>
<input type="radio" name="method" id="uv"><label for="uv">uv</label>
<div>
<h3>uv, from PyPI (all supported targets)</h3>
<pre><code>uv tool install covane</code></pre>
<p>Installs <code>covane</code> in its own environment from the wheel for your platform;
<code>uv</code> checks the hash that PyPI lists.</p>
</div>
<input type="radio" name="method" id="archive"><label for="archive">Archive</label>
<div>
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
</div>
</div>
</section>`;

const QUICK_START = `<section id="quick-start">
<h2>Quick start</h2>
<div class="choices" role="group" aria-label="Coverage input">
<input type="radio" name="input" id="input-swiftpm" checked><label for="input-swiftpm">SwiftPM</label>
<div>
<p>Run your package's tests with coverage enabled.</p>
<pre><code>swift test --enable-code-coverage
covane --output build/site</code></pre>
</div>
<input type="radio" name="input" id="input-export"><label for="input-export">LLVM export</label>
<div>
<p>Make the export with <code>llvm-cov export</code> and name it, along with the folder of
sources.</p>
<pre><code>covane --export coverage.json --sources src --output build/site</code></pre>
</div>
</div>
<p>Serve the report and open <a href="http://localhost:8000">localhost:8000</a>:</p>
<pre><code>python3 -m http.server -d build/site</code></pre>
<details>
<summary>Publish from CI</summary>
<p>For a SwiftPM package on GitHub, set the repository's Pages source to GitHub Actions and
add this as <code>.github/workflows/ci.yml</code>:</p>
<pre><code>on: { push: { branches: [main] }, pull_request: {} }
jobs:
  ci:
    uses: edudar-dev/covane/.github/workflows/swift.yml@v0.10.0
    permissions: { contents: write, pages: write, id-token: write }</code></pre>
<p>It builds and tests, writes the report, and publishes it on pushes to the default branch.
The <a href="${REPOSITORY}#use-in-ci">README</a> covers other
projects and places to publish. Run <code>covane --help</code> for every option.</p>
</details>
</section>`;

const PLATFORMS = `<section>
<h2>Supported targets</h2>
<ul>
<li>macOS 12 or later · Apple silicon and Intel</li>
<li>Linux · x64 and ARM64</li>
<li>Windows · x64</li>
</ul>
</section>
<section>
<h2>Platform notes</h2>
<p><b>SwiftPM</b> Without <code>--export</code>, covane runs <code>swift</code> and
<code>llvm-cov</code> from your toolchain. Publishing to a Git branch needs <code>git</code>.</p>
<p><b>macOS</b> The binaries are not notarized: if a browser downloaded the archive and
Gatekeeper blocks <code>covane</code>, run
<code>xattr -d com.apple.quarantine covane</code>.</p>
<p><b>Linux</b> Requires glibc 2.38 or later and a matching <code>libstdc++</code>, as in
Ubuntu 24.04. There is no musl build, so Alpine is not supported.</p>
<p><b>Windows</b> Requires the
<a href="https://learn.microsoft.com/cpp/windows/latest-supported-vc-redist">Microsoft
Visual C++ Redistributable</a>.</p>
</section>`;

const STYLES = `
header .mark, footer .mark { flex: none; }
footer .mark { width: 1rem; height: 1rem; vertical-align: -.15rem; margin-right: .5rem; }
.caption {
  display: block; color: var(--muted); font: 600 .73rem/1.4 var(--mono); letter-spacing: .09em;
  text-transform: uppercase;
}
#how pre { margin-top: .4rem; }
#how pre span { color: var(--link); font-weight: 650; }
#platforms h2 { font-size: 1.55rem; }
#platforms p, #platforms li { font-size: .93rem; }
#platforms b { margin-right: .6rem; }
@media screen {
  ${INPUTS.map(({ id }) =>
    `main:has(#input-${id}:not(:checked)) [data-input="${id}"] { display: none; }`).join("\n  ")}
}
/* A wide screenshot beside its phone one, at equal heights: each grows by its aspect ratio. */
.shots { display: flex; justify-content: center; align-items: flex-start; gap: .75rem; margin: .75rem 0 1rem; }
.shots figure { flex: var(--aspect) 1 0; min-width: 0; margin: 0; }
#report figure { margin-inline: 0; }
#report img { display: block; width: 100%; height: auto; border: 1px solid var(--border); border-radius: .5rem; }
@media (max-width: 39rem) {
  .shots .wide { display: none; }
  .shots .phone { flex: 0 1 20rem; }
}
`;

export const PAGE = edition({
  name: "covane",
  hue: HUE,
  icon: ICON,
  tagline: "Coverage reports and history for LLVM",
  description: "Turn llvm-cov export JSON into a static HTML coverage report and a Markdown " +
    "CI summary for SwiftPM, Xcode, clang C and C++, and Rust.",
  mascot: mascot.art,
  styles: mascot.styles + STYLES,
  links: LINKS,
  index: [
    ["how", "How it works"], ["report", "Report"], ["install", "Install"],
    ["quick-start", "Quick start"], ["platforms", "Platforms"]
  ],
  imprint: "edudar.dev &nbsp; / &nbsp; CLI",
  rows: [
    { content: HOW + "\n" + REPORT },
    { content: INSTALL + "\n" + QUICK_START },
    { id: "platforms", content: PLATFORMS }
  ],
  footer: `${MONO_MARK}Apache-2.0 license. <a href="${REPOSITORY}">edudar-dev/covane</a>`
});

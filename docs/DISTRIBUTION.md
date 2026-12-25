# Distribution

How Covane reaches its users (D11, D12, D14). User-facing install commands live in
[README.md](../README.md#installing). Release binaries and installers are packaged with
`edudar-dev/cli-pack`, and the website runs as one Cloudflare Worker at
<https://covane.edudar.dev>.

## Releases and channels

- GitHub Releases is the source of truth. `packaging.toml` configures `edudar-dev/cli-pack`
  (pinned at `v1.1.2` in the workflows), which generates the installers and feeds every
  package channel; this repository holds no channel publisher or installer code.
- A tag release attaches:
  - the SwiftPM artifact bundle (macOS universal + Linux `x64` and `arm64`) and its
    `.sha256`;
  - per-target archives (`covane-X.Y.Z-macos-arm64.tar.gz`, `-macos-x64.tar.gz`,
    `-linux-x64.tar.gz`, `-linux-arm64.tar.gz`, and `-windows-x64.zip`, each containing
    `LICENSE` and `README.md`);
  - `SHA256SUMS.txt` for those archives;
  - `release-meta.json` (each target's compatibility metadata: macOS floor and Linux static
    ABI);
  - `install.sh` and `install.ps1` (defaulting to the release they are attached to).
- Every channel enforces the macOS 12 deployment floor (D1). `cli-pack` reads the floor
  from the Mach-O headers, and `[platform.macos] min_version = "12"` in `packaging.toml`
  guards it: wheels are tagged for it, the Homebrew formula and npm launcher check it,
  and `install.sh` refuses older systems. Changing the deployment target requires updating
  `packaging.toml` as well.
- Linux release binaries (`linux-x64`, `linux-arm64`) are statically linked with the Swift
  Static Linux SDK (musl), so they carry no host `glibc` or `libstdc++` dependency and run
  on both glibc distributions and Alpine Linux. `[platform.linux] abi = "static"` in
  `packaging.toml` guards this in `cli-pack`, `build-release-binary.sh` checks that no
  `PT_INTERP` or `DT_NEEDED` entries are present, and `release.yml` verifies each binary
  end to end in Alpine and Ubuntu containers.
- Windows release binaries (`windows-x64`) are built with `--static-swift-stdlib` so they
  carry no Swift runtime DLLs, and `build-release-binary.sh` checks their COFF imports
  with `llvm-readobj --coff-imports`. They still require the Microsoft Visual C++
  Redistributable (`vcruntime*.dll`, `msvcp*.dll`) on the host: Swift 6.4's official
  Windows SDK ships `swift_static` libraries compiled with `/MD` (`MD_DynamicRelease`),
  which causes `lld-link` to reject static CRT (`/MT`) linking with a `RuntimeLibrary`
  mismatch. App-local bundling of the Microsoft runtime DLLs is not used because
  `cli-pack` packages single executables without companion runtime files and bundling
  proprietary Visual C++ binaries would add Microsoft redistribution constraints.
- CI and the release workflow run `cli-pack`'s smoke test against a stand-in script
  rather than the built binary, so the release workflow checks the real binary's
  architectures and `--help` output directly while asset preparation verifies its macOS
  floor.
- Installers and publishers verify `SHA256SUMS.txt`. Package channels begin at `0.4.0`
  (earlier releases lack the per-target archives, require macOS 15, and predate
  `covane --help`).

| Target | Release archive |
|---|---|
| `macos-arm64` | `covane-X.Y.Z-macos-arm64.tar.gz` |
| `macos-x64` | `covane-X.Y.Z-macos-x64.tar.gz` |
| `linux-x64` | `covane-X.Y.Z-linux-x64.tar.gz` |
| `linux-arm64` | `covane-X.Y.Z-linux-arm64.tar.gz` |
| `windows-x64` | `covane-X.Y.Z-windows-x64.zip` |

## Package channels

After creating the GitHub release, `.github/workflows/release.yml` runs one job per
channel when its corresponding repository variable is `true`.

| Channel | Publishes | Enabled by | Credential |
|---|---|---|---|
| Homebrew | `Formula/covane.rb` in `edudar-dev/homebrew-covane` | `PUBLISH_HOMEBREW` | secret `HOMEBREW_TAP_TOKEN` |
| npm | `@edudar.dev/covane` wrapper + one package per target | `PUBLISH_NPM` | trusted publishing |
| PyPI | `covane`, one wheel per target | `PUBLISH_PYPI` | trusted publishing |

- npm and PyPI use OIDC trusted publishing, requiring npm `11.5.1` or newer (Node 24).
- The PyPI job builds wheels with `cli-pack` and uploads them in a separate step, because
  PyPI's upload action fails when nested inside another composite action.
- Each of the six npm packages requires its own trusted publisher configured for
  `release.yml` with `npm publish` allowed. npm expires a newly created publisher that
  does not publish within two days while still showing it in `npm trust list` (failing
  with `E404`), so create publishers just before a release.

### Publishing an existing release

A `workflow_dispatch` run of `release.yml` with no `release_tag` builds assets as `0.0.0`
and publishes nothing. Supplying `release_tag` publishes that existing release to one
named channel (retrying a failed channel or populating a newly added channel).

| Input | Default | Meaning |
|---|---|---|
| `release_tag` | empty | Existing stable release tag; empty builds `0.0.0` only |
| `channel` | `npm` | `npm`, `pypi`, or `homebrew` |
| `dry_run` | `true` | Rehearse packaging without uploading |

Before the channel job runs, `.github/scripts/validate_release.py` rejects:

- tags that are not stable releases;
- real publishes (`dry_run: false`) whose `PUBLISH_*` variable is not `true`;
- real Homebrew publishes of any release other than the latest (which would downgrade the
  single formula in the tap).

## Website

One Cloudflare Worker (`covane-site`, entry point `site/worker.js`) serves
`covane.edudar.dev`.

- **Modules:**
  - `site/worker.js`: HTTP routing and installer proxy.
  - `site/page.js`: copy, install instructions, and interactive pickers.
  - `site/how.js`: flow artwork and report-history picker.
  - `site/preview.js`: live report preview frame.
  - `site/theming.js`: report theming overview, `.covane.json` palette picker, and CLI
    override summary.
  - `site/edition.js`: shared Edition layout.
  - `site/banner.js` and `site/circuits.js`: pixel landscape, owl, and paired coverage
    traces.
  - `site/gutters.js`: desktop side gutters.
- **Routes:**
  - `/` and `/index.html`: main landing page.
  - `/install.sh` and `/install.ps1`: proxied from GitHub's
    `releases/latest/download` redirect (avoiding GitHub REST API rate limits), setting
    `x-covane-release` to the resolved tag. Upstream fetch failures return `502`.
  - `/images/`: proxies README screenshots from `docs/images` on `main`. Upstream fetch
    failures return `502`.
  - Other paths return `404`; methods other than `GET` and `HEAD` return `405`.
- **Report preview:** embeds `https://edudar-dev.github.io/covane/` in a sandboxed iframe
  (scripts and popups allowed, top-level navigation blocked). It is the only third-party
  host request made by the page; "Open latest" links the same URL directly. An Expand
  checkbox gives the preview the full row on wide screens.
- **Layout and artwork:** follows Rolane's Edition layout with a newspaper masthead,
  rail icon, latest release link (resolved via GitHub redirect with a two-second timeout,
  omitted on failure), mobile icon navigation, pixel landscape with an owl tracking the
  12-second banner coverage sweep before returning to neutral, and numbered section index.
  How it works sits beside the report preview, install beside quick start, report theming
  beside `.covane.json` palette examples, and supported targets beside platform notes.
  - Banner traces float over the pine foreground with a left-edge fade mask and hollow
    commit markers kept inside the chart bounds.
  - Above `64rem` (outside print), full-height side gutters display ambient radial
    washes, ten unique depth-tiered source-code minimaps, `0°`/`45°`/`90°` connectors
    anchored with a breathing gap to `<main>` (re-anchoring via `ResizeObserver`),
    knockout glow nodes, and a horizontal fade mask (softened below `96rem`), with no
    `url(` references.
  - Gutter cycles share a multiple of the banner period, with at most two pulses active
    at once, peaking in opacity halfway along each route. Reduced motion keeps artwork
    static.
- **Theme, pickers, and scripts:** follows `prefers-color-scheme` and inlines CSS, JS,
  and icons (from `assets/icons/`). Radio-button pickers switch SwiftPM/LLVM export
  examples together, select the `covane publish` command for each destination, and preview
  `.covane.json` theme palettes without JavaScript. Lists only working install methods.
  - OKLCH palette at hue `245°` (light / dark): page `97.5% 0.010` / `15% 0.014`,
    surface `100% 0` / `20% 0.016`, code `94% 0.014` / `12% 0.012`, border `87% 0.016` /
    `29% 0.020`, text `22% 0.020` / `93% 0.010`, muted `48% 0.020` / `68% 0.018`, link
    `45% 0.115` / `76% 0.095`.
  - The CI example version pin matches `README.md` (enforced by test).
  - Cloudflare injects its Web Analytics beacon (`static.cloudflareinsights.com`) and Bot
    Fight Mode JavaScript detections at the edge; both are accepted.
- **Tests:** `node --test site/worker.test.mjs` verifies routes, commands, and pins; CI
  and Cloudflare Workers Builds run it.

### Deploying

Cloudflare Workers Builds deploys automatically on pushes to `main` touching `site/`.
Because Workers Builds does not wait for GitHub Actions, PR checks gate merges beforehand.

Dashboard settings:

- Production branch: `main`, root directory `/`, include paths `site/*`, build cache off.
- Build command: `node --test site/worker.test.mjs` (failure blocks deploy).
- Deploy command: `npx wrangler deploy --config site/wrangler.json`.
  `site/wrangler.json` configures Worker name `covane-site`, main module `worker.js`,
  custom domain `covane.edudar.dev`, `workers_dev: false`, `preview_urls: true`, an empty
  `previews` block, and no bindings.
- Branch preview command: `npx wrangler preview --config site/wrangler.json`, posting a
  `workers.dev` preview URL on the PR. Both commands pass `--config` because they run
  from the repository root.
- **Preview access control:** Cloudflare Access protects `workers.dev` previews
  ("Previews only"), so browsers require sign-in and unauthenticated requests (including
  `curl` to `/install.sh`) receive the Access login page. Production at
  `covane.edudar.dev` stays public.

Post-deploy checks: verify `/`, `/install.sh`, and `/install.ps1` return `200`, an unknown
path returns `404`, page commands work as written, and the live report preview loads.

If Workers Builds is unavailable, deploy manually via
`PUT /accounts/{account_id}/workers/scripts/covane-site` as `multipart/form-data` with a
`metadata` part (`{"main_module":"worker.js","compatibility_date":"2026-01-01"}`) and one
`application/javascript+module` part for each `.js` file in `site/`, named after the file
so relative imports resolve.

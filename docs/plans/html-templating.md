# Plan: move HTML, CSS and JS out of Swift into templates and static assets

Status: approved. Priority P2. Commits are sequential, each reviewed on its own.

## Context

`CovaneCore` currently embeds all HTML, CSS, SVG and inline JavaScript as Swift string
literals across ten files (~1,350 lines of presentation markup and assets mixed with
formatting and coverage logic):

- **CSS:** `SiteStylesheet.swift` (371 lines) holds the entire `report.css` inside one
  Swift multiline string, interpolating a 15-line `compactTable(_:)` helper twice.
- **JavaScript:** six standalone inline scripts (~208 lines total) sit inside
  `IndexPage.swift`, `SourcePage.swift`, `TestsPage.swift`, `HistoryPage.swift`,
  `ChartTooltip.swift` and `SeriesRescaling.swift`. None need runtime interpolation into
  JS code (`ChartTooltip` only interpolates two numeric constants).
- **HTML and SVG:** `IndexPage`, `SourcePage`, `TestsPage`, `HistoryPage`,
  `UnavailablePage`, `RootRedirectPage` (`PublishedLayout.swift`), `SiteHeader` and
  `CoverageTrend` mix view-model calculations with raw string concatenation. The five full
  pages also duplicate the same `<!doctype html>` document shell.

Maintaining web assets inside Swift strings loses syntax highlighting, formatting and
linting for HTML, CSS and JS, encourages ad-hoc string concatenation, and blurs the line
between data preparation and markup.

## Repo constraints

Any solution must fit Covane's existing architecture and release pipeline:

1. **No runtime file I/O in `CovaneCore` (D1):** `CovaneCore` works purely on values and
   returns rendered pages synchronously as `String`s.
2. **Single self-contained universal binary:** `scripts/package-release.sh` ships only
   `covane-X.Y.Z-macos/bin/covane` (universal `arm64` + `x86_64`) inside a SwiftPM
   artifact bundle, with Linux `x86_64` and `arm64` planned (DESIGN.md Backlog). Using
   `Bundle.module` (`.copy` / `.process`) would require shipping a sidecar
   `Covane_CovaneCore.bundle` beside the binary and performing runtime file I/O.
3. **Zero external dependencies today (D1):** `Package.swift` depends only on Foundation.
   Adding a package requires explicit approval and an update to D1.
4. **Swift 6 and CI matrix:** must compile cleanly under Swift 6 strict concurrency
   (`Sendable`) on macOS 15 (`macos-15`) and macOS 27 (`xcode-27`), pass
   `swift build --triple x86_64-apple-macosx15.0` and `scripts/package-release.sh`, and
   remain Linux-compatible.
5. **Output compatibility and HTML safety (D3, D4, D7, D8):** output file paths
   (`index.html`, `report.css`, `tests.html`, `coverage/<path>.html`, `totals.json`),
   inline `<script>` progressive enhancement, and default HTML escaping of all user- and
   CI-supplied text must be preserved. `JobSummary.swift` (Markdown) and `RunTotals.swift`
   (JSON) stay out of scope.
6. **Sample generator (`docs/plans/report-design/generate-samples.sh`):** compiles
   `render-samples.swift` by linking `CovaneCore` object files directly via `swiftc`.
   Adding an external SwiftPM module means updating `generate-samples.sh` to link that
   module as well (or running the generator as a SwiftPM executable).

## Templating framework investigation

### Templating engines

| Candidate | External deps (transitive) | Markup outside Swift? | Auto HTML escape? | Sync value API (D1)? | Swift 6 + Linux? | Composition | Assessment |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `hummingbird-project/swift-mustache` (v2.x) | 1 (0 transitive) | Yes (`.mustache`) | Yes (`{{x}}` escapes; `{{{x}}}` raw) | Yes (`MustacheTemplate` / `MustacheLibrary`) | Yes (`Sendable`, macOS + Linux) | Partials (`{{>p}}`) + inheritance (`{{<base}}`/`{{$slot}}`) | **Recommended** if 1 dep is acceptable |
| In-repo minimal Mustache renderer (~250–300 lines) | **0** | Yes (`.mustache`) | Yes (reuses `escapingHTML`) | Yes | Yes | Partials + layout wrapper | **Best zero-dep option**; keeps D1 unchanged |
| `groue/GRMustache.swift` (v6/v7) | 1 (0 transitive) | Yes (`.mustache`) | Yes | Yes | Yes (recent Swift 6/Linux support) | Partials + inheritance + filters | Heavier `Box`/ObjC-era API than `swift-mustache` |
| `vapor/leaf-kit` | 1 (4 transitive, incl. `swift-nio`) | Yes (`.leaf`) | **No** (raw by default) | **No** (`EventLoop` / `ByteBuffer` async) | Yes | `#extend` / `#export` | **Rejected:** pulls in SwiftNIO, async API, unsafe default escaping |
| `stencilproject/Stencil` | 1 (2 transitive, incl. `PathKit`) | Yes (`.stencil`) | **No** (raw by default) | Yes, via `[String: Any]` | Weak (`Any` / `Sendable` friction) | `{% extends %}` / `{% include %}` | **Rejected:** code-gen default (no HTML escape), `PathKit`, Swift 6 friction |
| `huggingface/swift-jinja` | 1 | Yes (`.jinja`) | **No** (plain-text chat prompts) | Yes | Yes | Jinja blocks | **Rejected:** wrong domain (LLM chat templates) |
| Swift HTML DSLs (`Elementary`, `swift-html`, `Plot`) | 1 (0 transitive) | **No** (HTML stays in `.swift`) | Yes | Yes | Yes | Swift components | **Rejected:** keeps HTML in Swift; still requires separate CSS/JS asset extraction |

Why Mustache (specifically `hummingbird-project/swift-mustache`) fits Covane best:

- **Logic-less templates enforce separation of concerns.** Mustache forbids arbitrary
  expressions and formatting inside templates, forcing `CovaneCore` to build plain,
  unit-testable `Sendable` view-model structs in Swift while `.mustache` files hold only
  structure.
- **Safe by default.** `{{value}}` HTML-escapes automatically; raw insertion
  (`{{{script}}}`, `{{{svg}}}`) is explicit and obvious in review.
- **Removes duplicated page shells.** Mustache template inheritance (`{{<layout}}` /
  `{{$content}}`) and partials (`{{>site-header}}`) unify the five duplicated HTML5
  document wrappers.
- **Minimal footprint.** `swift-mustache` 2.x has zero transitive dependencies, is
  actively maintained for Swift 6 strict concurrency, and supports macOS and Linux.

### Build-time asset embedding

To keep real `.mustache`, `.css` and `.js` files in the repository without adding a
runtime `.bundle` or file I/O to `CovaneCore`:

1. **In-repo SwiftPM build tool plugin (recommended):** a small Foundation-only build tool
   plugin (`Plugins/EmbedWebAssetsPlugin` + `Sources/EmbedWebAssets`) scans
   `Sources/CovaneCore/Web/` at build time and writes a single generated Swift file into
   `context.pluginWorkDirectoryURL` containing raw string literals (`#"""..."""#`).
   - Preserves logical paths/names (`templates`, `scripts`, `stylesheet`), compiles in
     milliseconds, adds zero external dependencies, keeps `CovaneCore` I/O-free (D1), and
     keeps `scripts/package-release.sh` shipping one universal binary.
   - Must be verified early (Commit 1) against `swift test`,
     `swift build --triple x86_64-apple-macosx15.0` and `scripts/package-release.sh`
     (`--arch arm64 --arch x86_64`).
2. **SwiftPM `.embedInCode(_:)` (not recommended):** built into SwiftPM 5.9+, but emits
   flat `[UInt8]` decimal arrays per file (slow Swift type-checking on larger assets like
   the ~17 KB `report.css`), flattens directory names into `PackageResources.<name>`, and
   has historical multi-architecture build issues under `--arch arm64 --arch x86_64`
   (SwiftPM #6969).
3. **Checked-in generated Swift file + script (fallback):** a script such as
   `scripts/embed-assets.sh` checked for drift in CI. Zero build-plugin risk across
   universal/cross builds, at the cost of a manual regeneration step when editing web
   assets. Use this fallback if Commit 1 uncovers universal-build plugin issues on macOS 15.

## Decisions

1. **Templating engine:** build a small in-repo Mustache-subset renderer (~250–300 lines
   of Swift) supporting `{{var}}` (HTML-escaped via `escapingHTML`), `{{{raw}}}`,
   `{{#section}}`, `{{^inverted}}` and `{{>partial}}`, plus a layout wrapper. This keeps
   D1 strictly zero-dependency (Foundation only) and leaves
   `docs/plans/report-design/generate-samples.sh` unchanged.
2. **Asset embedding mechanism:** use an in-repo SwiftPM build tool plugin
   (`EmbedWebAssetsPlugin`) generating raw string literals into
   `context.pluginWorkDirectoryURL`, with a checked-in generated file + CI drift check as
   the fallback if universal builds hit toolchain issues on macOS 15.
3. **Stylesheet layout:** split `report.css` into logical CSS files under
   `Sources/CovaneCore/Web/Styles/` (for example `01-base.css`, `02-source.css`,
   `03-index.css`, `04-history.css`, `05-tests.css`, `06-responsive.css`), expanding the
   two `compactTable` call sites directly so each file is pure valid CSS. The build tool
   plugin concatenates them in deterministic filename order into
   `EmbeddedWebAssets.stylesheet`, keeping `SiteStylesheet.contents` unchanged and every
   commit within the line budget.
4. **JavaScript stays inlined in emitted HTML (D3):** scripts move to standalone `.js`
   source files under `Sources/CovaneCore/Web/Scripts/` for editing and syntax checking,
   and are rendered inline inside `<script>...</script>` tags so the emitted site layout,
   relative paths and script-free degradation do not change.
5. **Public `CovaneCore` API and site output stay unchanged:** `SiteStylesheet.contents`,
   `IndexPage.html`, `SourcePage.html`, `TestsPage.html`, `HistoryPage.html`,
   `UnavailablePage.html`, `RootRedirectPage.html` and `CoverageTrend` keep their existing
   signatures, paths and visual output.
6. **Exact whitespace and performance guard on `SourcePage`:** `<td class="code"><code>`
   preserves literal whitespace, so the template must not add indentation inside `<code>`.
   Measure rendering time on a large source file before and after; if `Mirror` reflection
   per column span regresses performance, render each line's inner `codeHTML` spans with a
   small Swift helper while keeping the page shell, header, totals, table rows and minimap
   in `source.mustache`.

## Behaviour and file layout

Target layout inside `Sources/CovaneCore/`:

```text
Sources/CovaneCore/
  Web/
    Styles/
      01-base.css
      02-source.css
      03-index.css
      04-history.css
      05-tests.css
      06-responsive.css
    Scripts/
      index-sort-filter.js
      source-navigation.js
      tests-filter.js
      history-dates.js
      chart-tooltip.js
      series-rescaling.js
    Templates/
      layout.mustache
      partials/
        site-header.mustache
      index.mustache
      source.mustache
      tests.mustache
      history.mustache
      unavailable.mustache
      root-redirect.mustache
      sparkline.mustache
      trend-chart.mustache
  TemplateRenderer.swift
```

- `TemplateRenderer` parses all embedded `.mustache` strings once into an immutable
  `Sendable` template store (verified at initialization via unit tests so a syntax error
  or missing template fails tests immediately) and renders typed `TemplateValue` view
  models synchronously with no disk I/O.
- `ChartTooltip.swift` is removed once its script moves to `chart-tooltip.js` with named
  JS constants (`delayMilliseconds = 300`, `gapPixels = 10`). `SeriesRescaling.swift`
  keeps `Scale` and `markup(_:)`, reading its script from `EmbeddedWebAssets`.
- Because the in-repo renderer reuses `escapingHTML` (`HTMLText.swift`), HTML escaping
  behaviour stays identical to existing tests and samples.

## Commits

- [x] 1. Add `EmbedWebAssetsPlugin` and extract the six inline JS scripts into
  `Sources/CovaneCore/Web/Scripts/`. Remove `ChartTooltip.swift`. Verify universal build
  (`scripts/package-release.sh`), x86_64 build, `swift test` and `generate-samples.sh`.
- [x] 2. Split `report.css` out of `SiteStylesheet.swift` into ordered CSS files under
  `Sources/CovaneCore/Web/Styles/`, concatenated at build time by `EmbedWebAssetsPlugin`.
- [x] 3. Add the in-repo Mustache-subset renderer (`TemplateRenderer`), `layout.mustache`,
  `partials/site-header.mustache`, `unavailable.mustache` and `root-redirect.mustache`.
  Migrate `SiteHeader`, `UnavailablePage` and `RootRedirectPage`.
- [x] 4. Migrate `TestsPage` to view models and `tests.mustache`.
- [x] 5. Migrate `HistoryPage` to view models and `history.mustache`.
- [x] 6. Migrate `SourcePage` to view models and `source.mustache`, checking whitespace
  inside `<code>` and measuring large-file rendering time before and after.
- [x] 7. Migrate `IndexPage` to view models and `index.mustache` (with row/card partials
  as needed to avoid repeating module and file row markup).
- [ ] 8. Migrate `CoverageTrend` SVG and HTML plot wrapper to `sparkline.mustache` and
  `trend-chart.mustache`, keeping geometry and axis math in Swift.
- [ ] 9. Update `docs/DESIGN.md` (D1, D3), mark this plan done, regenerate samples with
  `docs/plans/report-design/generate-samples.sh` and run `verify-samples.py`.

## Verification

- **Per commit:** focused failing tests first (where introducing new renderer/asset
  behaviour), then:
  - `swift format lint --strict --recursive Package.swift Plugins Sources Tests`
  - `swift test`
  - `swift build --triple x86_64-apple-macosx15.0`
- **Commit 1 and Commit 3 (build pipeline / dependency changes):** also run
  `scripts/package-release.sh 0.0.0 build/release-check`, inspect `lipo -archs` and run
  the unpacked binary against a real export; check every `.js` file with `node --check`
  when available.
- **After page migrations and Commit 9:** run the built `covane` on Covane's own
  `llvm-cov export` (`scripts/test-report.sh`), run `generate-samples.sh` and
  `verify-samples.py`, and inspect rendered Index, Source, Tests, History and Unavailable
  pages through a local HTTP server (`python3 -m http.server`) in light and dark themes
  and at phone width.

# Covane Specification

Current behavioural contracts for `main`. Decision history and rationale live in
[DECISIONS.md](../DECISIONS.md); release packaging and the website live in
[DISTRIBUTION.md](../DISTRIBUTION.md); user-facing setup and option guides live in
[README.md](../../README.md).

## Specification index

| Document | Scope | Decisions |
|---|---|---|
| [README.md](README.md) | Package architecture, platform constraints, CLI conventions | D1 |
| [coverage-and-data.md](coverage-and-data.md) | `llvm-cov export` parsing, metrics, `totals.json`, baselines, unavailable runs | D2, D5, D6, D8, D15 |
| [report-ui.md](report-ui.md) | Static site layout, HTML/CSS/JS, themes, colour palettes, `covane colors`, badges | D3, D4 |
| [tests-and-history.md](tests-and-history.md) | JUnit groups, `covane time`, `covane record`, Tests page, `covane history` | D7, D10 |
| [publishing-and-ci.md](publishing-and-ci.md) | `covane publish`, Git refs, cloud storage, Actions, reusable workflows, Covane CI | D9, D16, D17 |

## Package architecture

- `CovaneCore` holds the domain logic and operates purely on values: it decodes coverage
  exports, computes line states, builds report models, and renders every HTML page, SVG
  chart, badge, JSON record, and Markdown summary as strings. Source file reading is
  injected as a closure by the caller so unit tests require no filesystem access.
- Web assets under `Sources/CovaneCore/Web/` are embedded at build time by
  `EmbedWebAssetsPlugin` (`EmbedWebAssets`). `CovaneCore` performs no runtime file I/O,
  and releases ship as a single binary.
- `CovaneCLI` (the `covane` executable) parses command-line arguments, reads and writes
  files, reads the clock, and invokes external executables: `git`, `swift`, `llvm-cov`,
  and `llvm-profdata` for coverage generation, cloud storage CLIs (`aws`, `gcloud`, `az`)
  for cloud publishing targets, and wrapped commands for `covane time` and
  `covane record`.
- Foundation is the only library dependency. Argument parsing is hand-written, and HTML
  and SVG output renders through the in-repo Mustache-subset `TemplateRenderer`.

## Platform and build constraints

- The macOS deployment target is macOS 12, the lowest release Swift 6.4 targets.
- CI tests and builds releases on `xcode-27` (macOS 27) with its default Swift toolchain,
  and on Linux (`x64`, `arm64`) and Windows (`x64`) with Swift 6.4. On macOS 12 through
  26, compiler availability checks enforce compatibility.
- Release binaries for `macos-arm64` and `macos-x64` are built separately with SwiftPM's
  native build system (`--build-system native`) and merged with `lipo`, because a single
  multi-architecture build fails to resolve `EmbedWebAssetsPlugin`.

## Command-line conventions

- Passing `--help` or `-h` where an option is expected prints that command's usage on
  stdout and exits with status `0`. Root `covane` help also lists the subcommands.
- In a value position (immediately after an option expecting an argument), `--help` and
  `-h` are treated as the option's literal value.
- Invalid arguments, including invoking `covane` with no arguments, print usage on stderr
  and exit with status `64`.
- Runtime failures (unreadable inputs, invalid data, failing subprocesses) print an error
  message on stderr and exit with status `1`.

# Plan: CovaneCLI target, CovaneCore subfolders, and CLI test coverage

Status: implemented (Commits 1–4). Priority P2.

## Context

`Sources/` currently has a flat 38-file `CovaneCore/` directory and an executable target
named `covane` (`Sources/covane/`). This creates two issues:

1. **Naming and organization:** `Sources/covane` repeats the package name rather than
   naming its role (`CovaneCLI`), and `Sources/CovaneCore` has grown into a flat list of
   unrelated files (CLI option parsing, `llvm-cov` decoding, HTML rendering, JUnit I/O).
2. **Missing CLI tests and dogfooding coverage:** `CovaneCoreTests` only runs the `covane`
   binary as an external subprocess in two files (`PagesBranchTests` and `RecordCLITests`).
   Because `swift test --enable-code-coverage` only instruments binaries linked into test
   bundles, `Sources/covane` is absent from Covane's own dogfooded coverage report (D9),
   and most of its files (`Git`, `PagesWorktree`, `Program`, `Publisher`, `Record`,
   `SiteFiles`, `SwiftPMCoverage`) have no unit tests.

## Decisions

1. **Rename `covane` target to `CovaneCLI` while keeping the `covane` binary:**
   - Declare `products: [.executable(name: "covane", targets: ["CovaneCLI"])]` in
     `Package.swift` so `swift build --product covane`, CI, and release packaging keep
     producing `covane`.
   - Move `Sources/covane/` to `Sources/CovaneCLI/`.
2. **Use `@main` in `CovaneCLI` so tests can `@testable import CovaneCLI`:**
   - Replace `main.swift` with `@main struct CovaneCommand` (e.g. `CovaneCommand.swift`)
     so `CovaneCLITests` can import `CovaneCLI` directly.
   - Importing `CovaneCLI` in `CovaneCLITests` links `CovaneCLI`'s object files into the
     test bundle, so `swift test --enable-code-coverage` and `covane` dogfooding
     automatically include `Sources/CovaneCLI/` in the report.
   - `SwiftPMExport` already collects all `"test"` targets from `swift package describe`
     (D2), so adding `CovaneCLITests` requires no changes to `SwiftPMExport`.
3. **Group `Sources/CovaneCore/` and `Tests/CovaneCoreTests/` into feature subfolders:**
   - Keep a single `CovaneCore` module (D1) and organize files into four Swift subfolders
     plus the existing `Web/` asset folder:
     - `Options/`: `CommandHelp`, `HistoryOptions`, `OptionValues`, `PublishOptions`,
       `RecordOptions`, `ReportOptions`, `UnavailableOptions`.
     - `Coverage/`: `BaselineComparison`, `BranchCoverage`, `CoverageExport`,
       `CoverageTier`, `CoverageTrend`, `LineCoverage`, `OverallCoverage`,
       `ReportTotals`, `ReportedCommit`, `RunTotals`, `SeriesRescaling`, `SourceRoot`,
       `SwiftPMExport`.
     - `Site/`: `CoverageSite`, `HTMLText`, `HistoryPage`, `IndexPage`, `JobSummary`,
       `PublishedLayout`, `PublishedRuns`, `ReportHeader`, `SiteHeader`, `SiteStylesheet`,
       `SourcePage`, `TemplateRenderer`, `TestsPage`, `UnavailablePage`, `UnavailableSite`.
     - `Testing/`: `JUnitFolder`, `JUnitWriter`, `TestResults`.
     - `Web/`: unchanged (`Scripts/`, `Styles/`, `Templates/`).
   - Mirror the same `Options/`, `Coverage/`, `Site/`, `Testing/` subfolders in
     `Tests/CovaneCoreTests/`.

## Commit sequence

Each commit builds, passes `swift format lint`, `swift test`, and the `x86_64` build:

1. **Group `CovaneCore` and `CovaneCoreTests` into feature subfolders.**
   Move files under `Sources/CovaneCore/{Options,Coverage,Site,Testing}/` and
   `Tests/CovaneCoreTests/{Options,Coverage,Site,Testing}/`. No behavior or `Package.swift`
   changes.
2. **Rename `Sources/covane` to `Sources/CovaneCLI` and switch to `@main`.**
   Update `Package.swift` (`products` + target name), move `Sources/covane/` to
   `Sources/CovaneCLI/`, replace `main.swift` with `@main`, and update `AGENTS.md` /
   `docs/DESIGN.md` (D1) references.
3. **Add `CovaneCLITests` target and move existing CLI tests into it.**
   Add `.testTarget(name: "CovaneCLITests", dependencies: ["CovaneCLI", "CovaneCore"])`
   in `Package.swift`, move `PagesBranchTests.swift` and `RecordCLITests.swift` from
   `CovaneCoreTests` to `CovaneCLITests`, and verify `CovaneCLI` appears in `covane`'s
   own coverage export.
4. **Add unit tests for untested `CovaneCLI` components.**
   Add focused tests in `Tests/CovaneCLITests/` using `@testable import CovaneCLI` for
   `SiteFiles`, `Program`, `Git`, `PagesWorktree`, `Publisher`, `Record`, and
   `SwiftPMCoverage` (one or two small commits if needed to stay under the 350-line
   diff limit).

## Verification

- `swift format lint --strict --recursive Package.swift Plugins Sources Tests`
- `swift test`
- `swift build --build-system native --triple x86_64-apple-macosx12.0`
- Run `swift test --enable-code-coverage` and `swift run covane --output <tmp>` to
  confirm the generated HTML site includes both `CovaneCore` and `CovaneCLI` files, and
  inspect the site via `python3 -m http.server`.

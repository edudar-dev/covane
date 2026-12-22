# Plan: Accurate test timings under parallel execution (issue #15)
Status: proposed (open architectural decision).
## Context
In parallel `swift test --xunit-output` runs, Swift Testing's `Event.JUnitXMLRecorder`
records wall-clock `end - start` per test. That interval includes cooperative thread-pool
and `@MainActor` queueing wait, so sub-millisecond tests can report heavily inflated or
identical durations (for example, 28.23 s). Because JUnit XML collapses intervals into
scalar durations, true per-test execution time cannot be recovered mathematically after a
parallel run.
Triage from `edudar-dev/covane#15`:
- **Tracked outside Covane:** adding `@Suite(.serialized)` to `@MainActor` suites and
  offloading cooperative thread-pool blockers (`Process.waitUntilExit()`, semaphores,
  heavy synchronous I/O) in test projects.
- **Ruled out:** `--num-workers 1` (affects XCTest only), `.xcresult` bundles (known Swift
  Testing duration bugs), shrinking the cooperative thread pool, and post-hoc
  de-overlapping.
- **In scope to evaluate:**
  - **Option 3:** Shard-safe multi-XML ingestion for CI matrix sharding (`--no-parallel`
    per shard).
  - **Option 2:** Swift Testing JSON Event Stream (`--event-stream-output-path`) for a
    waterfall timeline and concurrency diagnostics.
  - **Option 4:** Process-sharded runner inside Covane.
### What Covane already has (`D1`, `D2`, `D3`, `D10`)
- `D1` scopes `CovaneCore` to pure value logic and `CovaneCLI` to argument parsing, file
  I/O, and running `git`, `swift`, `llvm-cov`, and wrapped commands (`covane record`,
  `covane time`).
- `D2` already handles SwiftPM test-artifact discovery across `.xctest` bundles, flat
  Linux/Windows `.xctest` executables, and Swift 6.4 Swift Build test targets (`.so`,
  `.dll`, `-test-runner`).
- `D10` supports `--junit <[label=]file|folder>` (`JUnitFolder.swift`), merges groups by
  label in `TestResults(merging:)`, nests suites by `::` or `.` segments in
  `TestsPage.swift`, and keeps runner-measured wall-clock `elapsedSeconds` (`--test-timing`
  / `covane time`) separate from per-case JUnit `seconds`.
## Options evaluated
### Option 3: Shard-safe multi-XML ingestion
Hardens Covane's multi-file `--junit` support so CI matrix sharding (`--no-parallel` per
shard) produces clean merged reports with zero runner complexity inside Covane. Gaps in
the current implementation:
1. **Suite merging:** `TestResults(merging:)` concatenates `cases` per group; `TestsPage`
   folds by `suite` visually, but suite-level metadata and ordering across shard XMLs are
   not explicitly unified.
2. **Cumulative serial time vs. wall-clock duration:** `TestResults.seconds` sums case
   durations, while `TestsPage` currently renders only `TestTiming.elapsedSeconds`. Both
   metrics need clear distinction when sharded runs report contention-free case times.
3. **Deduplication / retry policy:** `TestResults(merging:)` currently double-counts
   repeated `(suite, name)` entries from retries or overlapping shards.
4. **Empty vs. crash-truncated XMLs:** `TestResults(junitXML:)` throws
   `TestResultsError.malformedXML` on truncated XML (halting `report`, `unavailable`, and
   `publish` per `D10`), whereas a valid empty `<testsuites/>` parses as 0 cases. Shard
   truncation needs an explicit policy (surface which shard crashed or synthesize a
   failure).
5. **Discovery:** `JUnitFolder.swift` reads only top-level `.xml` files in a folder, not
   nested shard subfolders or globs.
### Option 2: Swift Testing JSON Event Stream (`--event-stream-output-path`)
Standalone diagnostic feature that consumes Swift Testing's JSON Event Stream to render a
waterfall timeline and concurrency diagnostics, making `@MainActor` and cooperative-pool
queueing directly visible without changing how `swift test` is invoked.
### Option 4: Process-sharded runner
Parallelizes across OS processes while running `--no-parallel` inside each worker:
- **Approach A (`swift test --skip-build`):** lower maintenance and cross-platform
  (`D9`: macOS, Linux x64/arm64, Windows x64), at ~0.5-1.5 s SwiftPM startup overhead per
  shard. Requires suite discovery, `--filter` regex escaping/anchoring, splitting XCTest
  (`--parallel --num-workers 1`) from Swift Testing (`--no-parallel`) due to SwiftPM's
  serial XML bug, `LLVM_PROFILE_FILE` isolation + `llvm-profdata merge` + `llvm-cov
  export`, and turning worker crashes into synthetic `<failure>` entries.
- **Approach B (direct `swiftpm-testing-helper` / `.xctest` execution):** fast launch and
  direct JSON Event Stream access, but high platform and SwiftPM coupling (especially
  alongside Swift 6.4 Swift Build test targets in `D2`).
## Open architectural decision
Choose one direction before writing implementation commits:
1. **Strictly a post-processor (Option 3 + Option 2, paired with an external sharding
   script):**
   - Best fit with `D1` and `D10`; avoids runner ownership and platform-specific process
     quirks.
   - Option 3 ships first, Option 2 follows as its own feature.
2. **Post-processor plus an opt-in `swift test --skip-build` runner subcommand:**
   - Keeps `CovaneCore` pure and isolates runner orchestration in `CovaneCLI` (like
     `covane time` / `covane record` in `D10`), after Option 3 lands.
3. **Direct test-binary runner (`swiftpm-testing-helper` / `.xctest`):**
   - Produces both sharded timings and JSON Event Streams in one command, at the cost of
     maintaining private SwiftPM/test-bundle execution across macOS, Linux, and Windows.
**Current recommendation:** start with **Option 3**, follow with **Option 2**, defer
**Option 4** until single-machine sharded runs show a concrete need beyond CI matrix
sharding, and **reject direct test-binary invocation** in favour of `swift test
--skip-build` if Option 4 is ever added.
## Next steps once decided
- If choosing **1** or **2**: split Option 3 into a dedicated implementation plan (dedup/retry
  policy, truncated-XML handling, folder/glob discovery, serial vs. wall-clock display) and
  update `docs/DESIGN.md` (`D10`) alongside the code.
- Plan Option 2 (`--event-stream-output-path` ingestion and waterfall rendering) separately
  once Option 3 is settled.

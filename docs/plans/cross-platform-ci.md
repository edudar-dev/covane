# Plan: Linux and Windows CI builds and tests

Status: draft, waiting for review. Priority P2.

## Context

Covane is not a macOS-only tool, yet `.github/workflows/ci.yml` only builds and tests on
macOS (`macos-15` and `xcode-27`). Several parts of `CovaneCore`, `CovaneCLI`, and
`CovaneCLITests` currently assume macOS or POSIX:

1. `Sources/CovaneCore/Testing/TestResults.swift` imports only `Foundation`; on Linux and
   Windows, `XMLParser` lives in `FoundationXML`.
2. `Sources/CovaneCore/Coverage/SwiftPMExport.swift` and
   `Sources/CovaneCLI/SwiftPMCoverage.swift` assume macOS `.xctest/Contents/MacOS/`
   bundles and `xcrun llvm-cov`. On Linux and Windows, SwiftPM builds flat `.xctest`
   executables in `binFolder` and `llvm-cov` is invoked directly without `xcrun`.
3. `Sources/CovaneCLI/Program.swift`, `Git.swift`, and `Record.swift` launch commands via
   `/usr/bin/env`, which does not exist on Windows. `Record.swift` also uses `Dispatch`
   without `import Dispatch` and `executable.contains("/")` for path detection, and
   `CovaneCommand.swift` / `Record.swift` call `exit(_:)` without importing the C stdlib
   (`Glibc` / `ucrt`) needed on Linux and Windows.
4. `Tests/CovaneCLITests/` uses `/bin/sh`, `/usr/bin/git`, and `"covane"` without `.exe` on
   Windows.

Release artifact packaging for Linux and Windows remains a separate task (tracked in
`docs/DESIGN.md` Backlog).

## Decisions

1. **Run both `swift build --product covane` and `swift test` on Linux and Windows in CI:**
   - Add `test-linux` (`ubuntu-24.04`) and `test-windows` (`windows-2022`) jobs to
     `.github/workflows/ci.yml` using `swift-actions/setup-swift@v2`.
   - Keep `test-macos-15`, `test-macos-27`, `packaging`, and `publish` unchanged.
2. **Support `llvm-cov` auto-export on Linux and Windows:**
   - Parameterize `SwiftPMExport` with a `SwiftPMPlatform` (`.macOS` bundle layout vs
     `.flatExecutable` layout, defaulting to `.current`) so unit tests can verify both
     layouts on any host OS.
   - Rename `xcrunArguments` to `llvmCovArguments` (always `["llvm-cov", "export", ...]`);
     `SwiftPMCoverage` prepends `"xcrun"` only on macOS.
3. **Resolve executables from `PATH` instead of `/usr/bin/env`:**
   - Add a single `resolveExecutable(_:)` helper in `CovaneCLI` used by `Program.swift`,
     `Git.swift`, and `Record.swift`.
   - Support `/` and `\` separators on Windows and `PATHEXT` lookup when searching `PATH`.
   - Centralize process exit in an `exitProcess(_:)` helper so platform C-library imports
     (`Darwin` / `Glibc` / `Musl` / `ucrt`) live in one file.

## Commit sequence

Each commit builds, passes `swift format lint --strict`, `swift test`, and the `x86_64`
macOS build:

1. **Support `FoundationXML` and non-macOS `SwiftPMExport` layouts in `CovaneCore`.**
   - Conditionally `import FoundationXML` in `TestResults.swift`.
   - Add `SwiftPMPlatform` and `llvmCovArguments` to `SwiftPMExport.swift`, with tests in
     `SwiftPMExportTests.swift` covering both `.macOS` and `.flatExecutable` layouts.
2. **Make `CovaneCLI` process launching, `record`, and `llvm-cov` cross-platform.**
   - Add `resolveExecutable(_:)` and `exitProcess(_:)` helpers in `CovaneCLI`.
   - Update `Program.swift`, `Git.swift`, `Record.swift`, and `CovaneCommand.swift` to use
     them (removing `/usr/bin/env` and adding `import Dispatch` in `Record.swift`).
   - Update `SwiftPMCoverage.swift` to invoke `llvm-cov` directly on non-macOS.
   - Add unit tests for `resolveExecutable` in `ProgramTests.swift`.
3. **Make `CovaneCLITests` cross-platform.**
   - Update `CovaneTestSupport.swift` for `covane.exe` on Windows and executable lookup
     from test binaries on Linux/Windows.
   - Update `ProgramTests.swift`, `RecordCLITests.swift`, `PagesBranchTests.swift`, and
     `GitTests.swift` to avoid `/bin/sh` and `/usr/bin/git` on Windows.
4. **Add Linux and Windows CI jobs and update `docs/DESIGN.md`.**
   - Add `test-linux` and `test-windows` jobs to `.github/workflows/ci.yml`.
   - Update `docs/DESIGN.md` (D1, D2) and mark this plan done.

## Verification

- Locally on macOS after every commit:
  - `swift format lint --strict --recursive Package.swift Sources Tests`
  - `swift test`
  - `swift build --build-system native --triple x86_64-apple-macosx12.0`
- On GitHub Actions after Commit 4 is pushed:
  - `test-linux` (`ubuntu-24.04`) and `test-windows` (`windows-2022`) pass `swift build` and
    `swift test`, alongside `test-macos-15`, `test-macos-27`, and `packaging`.

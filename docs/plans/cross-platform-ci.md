# Plan: Cross-platform CI, releases, and setup Action (macOS, Linux, Windows)

Status: done. Priority P2.

## Context

Covane is not a macOS-only tool, yet CI, release builds, `packaging.toml`, and
`setup/action.yml` currently only support macOS (`macos-arm64`, `macos-x64`). Several
parts of `CovaneCore`, `CovaneCLI`, and `CovaneCLITests` also assume macOS or POSIX:

1. `Sources/CovaneCore/Testing/TestResults.swift` used `XMLParser` (`FoundationXML` on
   Linux and Windows), which required `libxml2` (absent as a static library on Windows).
   Replaced with a zero-dependency pure-Swift JUnit XML parser so `--static-swift-stdlib`
   produces standalone Linux and Windows binaries without extra DLLs.
2. `Sources/CovaneCore/Coverage/SourceRoot.swift` only handles `/` separators and exact
   case, whereas `llvm-cov export` on Windows emits backslash paths and drive letters.
3. `Sources/CovaneCore/Coverage/SwiftPMExport.swift` and
   `Sources/CovaneCLI/SwiftPMCoverage.swift` assume macOS `.xctest/Contents/MacOS/`
   bundles and `xcrun llvm-cov`. On Linux and Windows, SwiftPM builds flat `.xctest`
   executables in `binFolder` and `llvm-cov` runs directly without `xcrun`.
4. `Sources/CovaneCLI/Program.swift`, `Git.swift`, and `Record.swift` launch commands via
   `/usr/bin/env`, which does not exist on Windows. `Record.swift` also needs
   `import Dispatch`, and `CovaneCommand.swift` / `Record.swift` call `exit(_:)` without
   importing the platform C library (`Glibc` / `Musl` / `ucrt`).
5. `Tests/CovaneCLITests/` uses `/bin/sh`, `/usr/bin/git`, and `"covane"` without `.exe` on
   Windows.

## Decisions

1. **Targets and runners (CI and releases match):**
   - Release targets in `packaging.toml` and `release.yml`: `macos-arm64`, `macos-x64`,
     `linux-x64`, `linux-arm64`, and `windows-x64`.
   - CI runners in `ci.yml`: unified `test-cross-platform` matrix across `xcode-27`
     (`macOS 27`), `ubuntu-24.04` (`Linux x64`), `ubuntu-24.04-arm` (`Linux arm64`), and
     `windows-2022` (`Windows x64`) on every push and PR, with `publish` on `xcode-27`.
   - Linux and Windows jobs use Swift `6.4` via `SwiftyLab/setup-swift@v1`.
2. **CI verification depth on Linux and Windows:**
   - Each Linux and Windows job runs `swift build --product covane`,
     `swift test --enable-code-coverage`, and an end-to-end smoke run of the built `covane`
     binary on Covane's own coverage export (`--output build/site`).
3. **Standalone binary linking:**
   - Linux (`ubuntu-24.04`, `ubuntu-24.04-arm`) and Windows (`windows-2022`) release builds
     build natively with `swift build -c release --static-swift-stdlib --product covane`,
     producing standalone binaries with no extra Swift runtime DLLs on Windows.
4. **Cross-platform `CovaneCore` and `CovaneCLI` behaviour:**
   - `SourceRoot` normalizes `\` to `/` and matches Windows drive-letter prefixes
     case-insensitively so generated site paths are always POSIX `/` URLs.
   - `SwiftPMExport` takes `SwiftPMPlatform` (`.macOS` bundle layout vs `.flatExecutable`
     layout, defaulting to `.current`) and exposes `llvmCovArguments`; `SwiftPMCoverage`
     prepends `"xcrun"` only on macOS.
   - `Program.swift`, `Git.swift`, and `Record.swift` resolve executables via a shared
     `resolveExecutable(_:)` (`PATH` + `PATHEXT` on Windows) instead of `/usr/bin/env`.
     Process exit is centralized in `exitProcess(_:)`.
5. **Release assets, SwiftPM artifact bundle, and `setup/` GitHub Action:**
   - `release.yml` fans out native builds across `xcode-27` (universal macOS),
     `ubuntu-24.04` (`linux-x64`), `ubuntu-24.04-arm` (`linux-arm64`), and `windows-2022`
     (`windows-x64`), then assembles:
     - Per-target archives (`covane-X.Y.Z-<target>.tar.gz` for macOS/Linux,
       `covane-X.Y.Z-windows-x64.zip` for Windows) + `SHA256SUMS.txt` + `install.sh` +
       `install.ps1` via `edudar/cli-pack`.
     - Multi-platform `covane-X.Y.Z.artifactbundle.zip` (macOS universal + Linux x86_64 +
       Linux arm64) and its `.sha256` for SwiftPM `binaryTarget` consumers.
   - `setup/action.yml` and `setup/install.sh` run on macOS, Linux, and Windows runners,
     downloading the runner's per-target archive and verifying it against `SHA256SUMS.txt`.

## Commit sequence

Each commit builds, passes `swift format lint --strict`, `swift test`, and the `x86_64`
macOS build:

1. **`CovaneCore` portability: `FoundationXML`, Windows `SourceRoot` paths, and `SwiftPMExport`.**
   - Conditionally `import FoundationXML` in `TestResults.swift`.
   - Normalize `\` to `/` and drive-letter case in `SourceRoot.swift`, with unit tests.
   - Add `SwiftPMPlatform` and `llvmCovArguments` to `SwiftPMExport.swift`, with unit tests
     covering `.macOS` and `.flatExecutable` layouts.
2. **`CovaneCLI` portability: `PATH` resolution, `exitProcess`, `Dispatch`, and `llvm-cov`.**
   - Add `resolveExecutable(_:)` and `exitProcess(_:)` in `CovaneCLI`.
   - Update `Program.swift`, `Git.swift`, `Record.swift`, and `CovaneCommand.swift` to use
     them (removing `/usr/bin/env`, adding `import Dispatch` in `Record.swift`).
   - Update `SwiftPMCoverage.swift` to invoke `llvm-cov` directly on non-macOS.
   - Add unit tests for `resolveExecutable` in `ProgramTests.swift`.
3. **`CovaneCLITests` portability.**
   - Update `CovaneTestSupport.swift` for `covane.exe` on Windows and test-binary lookup on
     Linux/Windows.
   - Update `ProgramTests.swift`, `RecordCLITests.swift`, `PagesBranchTests.swift`, and
     `GitTests.swift` to avoid `/bin/sh` and `/usr/bin/git` on Windows.
4. **Cross-platform CI matrix in `.github/workflows/ci.yml`.**
   - Unify `macOS 27`, `Linux x64` (`ubuntu-24.04`), `Linux arm64` (`ubuntu-24.04-arm`),
     and `Windows x64` (`windows-2022`) into `test-cross-platform` with Swift `6.4`,
     running `swift build`, `swift test --enable-code-coverage`, and an end-to-end
     `covane` smoke run on Covane's own coverage, with `publish` on `xcode-27`.
5. **Cross-platform release workflow, `packaging.toml`, artifact bundle, and `setup/` Action.**
   - Update `packaging.toml` targets to include `linux-x64`, `linux-arm64`, `windows-x64`.
   - Update `scripts/package-release.sh` (or an assemble step) to package macOS + Linux
     x86_64/arm64 into `covane-X.Y.Z.artifactbundle.zip`.
   - Fan out `release.yml` builds across macOS, Linux x64/arm64, and Windows x64, then run
     `cli-pack` `prepare-release` and publish the GitHub Release.
   - Update `setup/action.yml` and `setup/install.sh` to install the per-target archive and
     verify `SHA256SUMS.txt` on macOS, Linux, and Windows.
6. **Documentation updates (`docs/DESIGN.md`, `README.md`, and plan status).**
   - Update `docs/DESIGN.md` (`D1`, `D2`, `D9`, `D11`, Backlog) and `README.md` for Linux
     and Windows support.

## Verification

- Locally on macOS after every commit:
  - `swift format lint --strict --recursive Package.swift Sources Tests`
  - `swift test`
  - `swift build --build-system native --triple x86_64-apple-macosx12.0`
- For `scripts/package-release.sh` / `setup/install.sh` changes:
  - Run `scripts/package-release.sh` locally and verify bundle layout, `lipo -archs`, and
    `covane` usage output.
  - Smoke-test `setup/install.sh` against a local directory (`COVANE_RELEASE_URL=file://...`).
- On GitHub Actions after pushing:
  - `macOS 27`, `Linux x64`, `Linux arm64`, `Windows x64`, and `Packaging` all pass.
  - Manual `workflow_dispatch` run of `release.yml` builds and packages `v0.0.0` across all
    5 targets without publishing.

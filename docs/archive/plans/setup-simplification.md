# Plan: set up Covane without a script

Status: done 2026-12-02; frozen. CI passed on both images on `1d3f998`, on the second
attempt (the first lost name resolution on the macOS 27 runner). Covane read the export
made on macOS 27 and published the report; the macOS 15 job runs only the tests, so no
export has been made there. Decision 2 revised 2026-12-02, before commit 2, and again
during it (declared test targets' bundles only). Priority P2.

## Context

A SwiftPM repository that adopts Covane needs its own copy of what
`scripts/test-report.sh` does: find the build folder and `default.profdata`, list every
test bundle, call `xcrun llvm-cov export` with an ignore pattern, collect the JUnit
files into `--junit` arguments, and read the commit subject from git. The README shows
the same shell under "Usage", and its CI example leaves it as a comment.

None of it is specific to a repository. With Swift 6.4.2:

- `swift test --enable-code-coverage` leaves `default.profdata` beside the path
  `swift test --show-codecov-path` prints, and the test bundles are in
  `swift build --show-bin-path`.
- SwiftPM also writes an export at that path, but it can't be used: in a scratch package
  with two test targets it covered only the first bundle, silently leaving out the other
  target's source. With the deprecated `--build-system native` it covered both.
  `llvm-cov export` given both bundles covered both.
- After a failed assertion, a crash or a build error, neither the export nor the profile
  was left behind.
- After a plain `swift test` both stayed from the earlier run. `llvm-cov export` on the
  rebuilt bundles then failed with "no coverage data found", while SwiftPM's old export
  would have read as current.
- Bundles of removed or renamed test targets stay in the bin folder. Passed to
  `llvm-cov export`, they made the report fail (a source file gone, or shorter than the
  old coverage reaches) or, with the file still long enough, silently added old lines:
  9 of 15 covered where the current bundles give 9 of 9.
- Files outside `Sources` are no longer refused (commit 1).

## Target

```yaml
- uses: edudar/covane/setup@v0.4.0
- name: Tests
  run: |
    mkdir -p build/results
    swift test --enable-code-coverage --xunit-output build/results/tests.xml
- name: Report
  run: |
    covane --output build/site --junit unit=build/results --title "Kit" \
      --pages-branch gh-pages --summary "$GITHUB_STEP_SUMMARY"
```

The publish step stays as it is, apart from `--junit unit=build/results`. Locally the
same commands work, with no script. `swift test` does not create the xunit output folder
and fails without it, so the docs and CI of commit 5 need the `mkdir` too. A package with
XCTest tests also needs `--parallel` on the test step: without it no XCTest XML was
written.

## Decisions to review

1. **Files outside `--sources` are left out** of the report instead of stopping the
   command. If no file is inside, it still fails, naming the folder. This also replaces
   `-ignore-filename-regex`. The cost: a `--sources` that is too narrow now gives a
   smaller report rather than an error. A note on stderr gives the number left out.
2. **`--export` is optional.** Without it the command makes the export itself, for the
   SwiftPM package in the current folder:
   - it asks `swift package describe --type json`, `swift build --show-bin-path` and
     `swift test --show-codecov-path`;
   - it runs `xcrun llvm-cov export -skip-functions` with the `default.profdata` beside
     the codecov path and, as objects, the bin folder's bundles of the declared test
     targets (`<target>.xctest`, default build system) or its
     `<package>PackageTests.xctest` (native build system);
   - other bundles in the bin folder are ignored, with a note on stderr;
   - under the default build system, a declared test target with no bundle is an error;
   - with no profile or no usable bundle, it fails saying to run the tests with
     `--enable-code-coverage`; if `llvm-cov` fails, its message is passed on.
   `--sources` defaults to `Sources`. Xcode, clang and Rust projects, and builds with
   their own `--scratch-path` or configuration, pass `--export` as today. Rejected:
   reading SwiftPM's own export, which can miss test targets and outlive its run;
   passing every bundle in the bin folder, since left-over ones break the report or add
   old lines to it.
3. **`--junit` also takes a folder** (`[label=]folder`): every `.xml` file in it, by
   name. Which files SwiftPM writes depends on the frameworks and flags (on this package
   only `tests-swift-testing.xml`), so naming both, as the README does, can fail.
   - For a report, a missing or empty folder is an error.
   - For `publish` and `unavailable` it is a note on stderr, since the tests may have
     stopped before writing anything.
4. **The commit and subject come from git by default**, as `publish` already does.
   `--commit` and `--subject` override them. Outside a git checkout both are left out.
5. **`scripts/test-report.sh` is deleted.** Covane's CI calls the binary it built, so it
   exercises the same path an adopter uses.

Not planned:

- A command that runs the tests: flags differ between repositories, and CI needs the
  test step's own outcome for `publish`.
- A report Action wrapping these calls: after the changes above it would hide two
  commands behind as many lines of YAML.
- Defaults for `--output`, `--title` or `--pages-branch`: each is one short flag, and
  guessing them would change where files go or what is fetched.

## Commits

Each is test-first, leaves CI working and stops for approval.

1. Leave out files outside the sources folder; D2 and D3, README.
2. `--export` and `--sources` optional; D1, D2, README.
3. `--junit` folders for all three commands; D10, README.
4. Commit and subject from git for reports; D5, D7, README.
5. CI calls `covane` directly and the script goes; D9, README "Usage", "Use in CI" and
   "Building".

## Verifying

- Unit tests for the filtering, the option defaults, the bundles chosen from the package
  description and the bin folder, the `llvm-cov` arguments for them and which files a
  folder yields.
- After commit 2: a report from this package with no `--export`, compared with the
  script's output, and looked at over localhost.
- After commit 2, on a scratch package with two test targets: both sources are in the
  report, with the default and the native build system; a plain `swift test` or a
  failing one then makes the command fail instead of reporting. Also with hyphens in
  the package's and a test target's names.
- A bundle left in the bin folder by a removed or renamed test target: it is ignored
  with a note, and neither breaks the export nor adds old coverage.
- Swift Testing XML with several test targets: that one file holds every target's
  results.
- CI on both images after commit 5, including the export's format version there.

## Afterwards

Release 0.4.0 (only when told), so the target above works as written. The website plan
shows the same steps.

# Covane

Covane turns the JSON from `llvm-cov export` into a static HTML coverage report and a
Markdown summary for CI job pages. It works for any project whose coverage comes from
llvm-cov: SwiftPM and Xcode projects, clang C and C++, Rust through `cargo llvm-cov`.

- An index with one row per module (the first folder under the sources folder), each
  folding out its files: a bar, line coverage, missed and total lines. Columns sort, and
  a filter finds files by path. When the export has branch data (clang and Rust, not
  Swift) the table also gets Branches and Conditions (MC/DC) columns, each covered of
  total with its percentage; they are left out when there is no such data, and on phones.
- A page per source file: a gutter stripe per code line (covered, partly covered,
  missed), hit counts, never-run regions underlined, a minimap of misses, and `n` / `p`
  to jump between them.
- A test results page from JUnit XML: failures first with their messages, then every
  suite folding out its cases.
- Every page has the project's name and Coverage and Tests tabs (Tests only when there
  are test results).
- Light and dark themes, usable at phone width, readable with scripts off.
- Relative paths only, so the site can go to GitHub Pages or a CI artifact as is. No
  checkout path appears in it.
- Line totals count each line once, so they differ slightly from `llvm-cov report`,
  which counts lines per function.

## Installing

Each release on GitHub has `covane-X.Y.Z.artifactbundle.zip`, with its SHA-256 in a
`.sha256` file beside it. The binary inside runs on Apple silicon and Intel Macs:

```bash
shasum -a 256 -c covane-0.1.0.artifactbundle.zip.sha256
```

```bash
unzip covane-0.1.0.artifactbundle.zip
```

```bash
covane-0.1.0.artifactbundle/covane-0.1.0-macos/bin/covane
```

## Usage

Build an export, then the site. For a SwiftPM package:

```bash
swift test --enable-code-coverage --xunit-output tests.xml
```

```bash
bin=$(swift build --show-bin-path)
profile="$(dirname "$(swift test --show-codecov-path)")/default.profdata"
objects=()
for bundle in "$bin"/*Tests.xctest; do
    name=$(basename "$bundle" .xctest)
    objects+=(-object "$bundle/Contents/MacOS/$name")
done
xcrun llvm-cov export "${objects[@]}" -instr-profile="$profile" \
    -ignore-filename-regex='(/Tests/|/\.build/)' -skip-functions > coverage.json
```

```bash
covane --export coverage.json --sources Sources --output site --summary summary.md \
    --junit tests.xml --junit tests-swift-testing.xml
```

Options:

- `--export <file>`: the `llvm-cov export` JSON (format version 3).
- `--sources <folder>`: the folder every covered file sits under; pages are named
  relative to it.
- `--output <folder>`: where the site goes. Files already there are overwritten, never
  deleted.
- `--summary <file>`: write the Markdown summary there.
- `--title <text>`: the project's name, in every page's heading and title. Defaults to
  `Coverage`.
- `--commit <sha>`: show the commit in the headline.
- `--subject <text>`: the commit's first message line, recorded in `totals.json` for
  `covane history`.
- `--baseline <totals.json>`: the `totals.json` of an earlier run. The coverage table
  gets a Change column (percentage points per module and file, `new` for files the
  earlier run lacked); the headline and the Markdown summary show the total's change.
  The command fails if the file can't be read or isn't a version this Covane reads.
- `--pages-branch <name>`: instead of a file, compare with the newest run that has
  coverage published under `tests/<commit>/totals.json` on that branch (such as
  `gh-pages`) of the repository you run in. Covane fetches the branch from `origin` with
  `git`. If the branch, the remote or a usable run is missing, or a run's file can't be
  read, a note on stderr says so and the report is built without it. Not together with
  `--baseline`.
- `--junit <file>`: JUnit XML test results, as many as the run wrote. Covane writes
  `tests.html` from them, with failures first and every suite folding out its cases,
  and the headline shows the counts and links it. `swift test --xunit-output x.xml`
  writes `x.xml` for XCTest and `x-swift-testing.xml` for Swift Testing; pass whichever
  exist.
- `--tests <n> --failed <n> --skipped <n>`: show test counts in the headline without a
  results page (all three or none). Not together with `--junit`.

The export and the sources must come from the same checkout: the command fails, naming
the file, if a source file is shorter than its coverage reaches.

Besides the pages, every run writes `totals.json` beside `index.html`: the commit, the
build date, test counts, and covered and total lines (and branches and conditions, when
the export has them) per module and file, for comparing runs. The format is in
[docs/DESIGN.md](docs/DESIGN.md) (D5).

### History

For a site that keeps one folder per commit (`tests/<commit>/`, each holding a run's
output), `covane history` writes the page above them:

```bash
covane history --runs site/tests --output site/tests/index.html --title "Kit"
```

The page redirects to the newest commit's report (no script) and lists every commit
with its date, line coverage and subject, newest first, so earlier ones stay reachable.
It reads each folder's `totals.json` and writes `report.css` beside the page. The
command fails, naming the folder, if the runs folder holds no run or a `totals.json` is
missing, unreadable or of another format version. Design: D7 in
[docs/DESIGN.md](docs/DESIGN.md).

### Runs without coverage

When the tests fail there is no profile data. `covane unavailable` still writes a folder
CI can publish for that commit:

```bash
covane unavailable --output site/tests/abc1234 --reason "Package tests failed" \
  --commit abc1234 --subject "Fix sorting" --title "Kit"
```

It writes `index.html` saying that coverage is not available and why, `report.css` and
a `totals.json` carrying the reason. `covane history` lists the commit with the reason
in place of coverage; `--baseline` refuses such a file. Design: D8 in
[docs/DESIGN.md](docs/DESIGN.md).

Exit status: 0 on success, 64 for bad arguments, 1 for anything else.

Why the report looks and counts the way it does: [docs/DESIGN.md](docs/DESIGN.md).

## Building

Swift 6 and macOS 15 or later:

```bash
swift build -c release
```

```bash
swift test
```

Covane reports on itself: the macOS 27 CI job builds Covane from the commit under test,
records coverage and JUnit XML, builds the site with that build and uploads it as the
`test-report` artifact. Pushes to `main` also publish it, with the earlier commits'
reports and a list of them, to GitHub Pages (https://edudar.github.io/covane/tests/).
To build the report locally:

```bash
swift build -c release --product covane
mkdir -p build/report && swift test --enable-code-coverage --xunit-output build/report/tests.xml
```

```bash
scripts/test-report.sh build/report build/report/site build/report/summary.md
```

Set `COVANE` to use another `covane` binary.

## Releasing

Push a tag `vX.Y.Z` on `main`. The release workflow lints, tests, builds the bundle
with `scripts/package-release.sh X.Y.Z build/release` and publishes it with its
SHA-256. The script runs locally too.

## License

Apache 2.0; see [LICENSE](LICENSE).

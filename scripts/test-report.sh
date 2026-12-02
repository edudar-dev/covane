#!/bin/bash
# Builds the HTML test and coverage report for a finished package run, with the pinned
# Covane built from this checkout (D9): Covane covers its own sources.
#
#   swift test --enable-code-coverage --xunit-output build/report/tests.xml
#   scripts/test-report.sh build/report build/report/site build/report/summary.md
#
# The first argument is the folder holding the JUnit XML files (Swift 6 writes
# tests.xml for XCTest and tests-swift-testing.xml for Swift Testing). The second
# receives the site: index.html, coverage/ and tests.html. The third receives the job
# summary's Markdown, kept out of the site. Coverage covers Sources.
#
# The optional fourth argument is a checkout of the gh-pages branch (D9). The newest run
# published there that has coverage becomes the baseline for the change column; without
# the argument, or without such a run, the report has no deltas. The commit's subject is
# always taken from git.
set -euo pipefail

usage="usage: test-report.sh <junit xml folder> <site folder> <summary file> [<pages checkout>]"
xml_dir=${1:?$usage}
out=${2:?$usage}
summary=${3:?$usage}
pages=${4:-}
root=$(cd "$(dirname "$0")/.." && pwd)
# `swift build -c release --product covane` writes it; COVANE names another binary.
covane=${COVANE:-$root/.build/release/covane}

rm -rf "$out"
mkdir -p "$out"

# Every test bundle is an object file for llvm-cov. The export and the sources must
# come from this same checkout; Covane fails if a source is shorter than its coverage
# reaches.
bin=$(swift build --show-bin-path --package-path "$root")
profile="$(dirname "$(swift test --show-codecov-path --package-path "$root")")/default.profdata"
objects=()
for bundle in "$bin"/*Tests.xctest; do
    name=$(basename "$bundle" .xctest)
    objects+=(-object "$bundle/Contents/MacOS/$name")
done
export_file=$(mktemp)
trap 'rm -f "$export_file"' EXIT
xcrun llvm-cov export "${objects[@]}" -instr-profile="$profile" \
    -ignore-filename-regex='(/Tests/|/\.build/)' -skip-functions > "$export_file"

junit=()
for file in "$xml_dir"/*.xml; do
    junit+=(--junit "$file")
done

# macOS's bash 3.2 treats an empty array as unset under `set -u`, hence the
# ${commit[@]+...} form, here and for the baseline below.
commit=()
if [ -n "${GITHUB_SHA:-}" ]; then
    commit=(--commit "${GITHUB_SHA:0:7}")
fi
baseline=()
if [ -n "$pages" ]; then
    baseline_file=$("$root/scripts/pages-baseline.sh" "$pages")
    if [ -n "$baseline_file" ]; then
        baseline=(--baseline "$baseline_file")
    fi
fi
subject=$(git -C "$root" log -1 --format=%s)
"$covane" --title "Covane" \
    --export "$export_file" --sources "$root/Sources" --output "$out" \
    --summary "$summary" --subject "$subject" ${commit[@]+"${commit[@]}"} \
    ${baseline[@]+"${baseline[@]}"} "${junit[@]}"
echo "Report written to $out"

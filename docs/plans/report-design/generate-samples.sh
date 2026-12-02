#!/bin/bash
# Generate actual CovaneCore output; the samples are not hand-authored mockups.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
cd "$root"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift test --enable-code-coverage --xunit-output "$work/tests.xml"
bin=$(swift build --show-bin-path)
profile="$(dirname "$(swift test --show-codecov-path)")/default.profdata"
objects=()
for bundle in "$bin"/*Tests.xctest; do
    name=$(basename "$bundle" .xctest)
    objects+=(-object "$bundle/Contents/MacOS/$name")
done
xcrun llvm-cov export "${objects[@]}" -instr-profile="$profile" \
    -ignore-filename-regex='(/Tests/|/\.build/)' -skip-functions > "$work/export.json"
swift build
if [ -f "$bin/CovaneCore.o" ]; then
    library=("$bin/CovaneCore.o")
    modules="$bin"
else
    library=("$bin"/CovaneCore.build/*.swift.o)
    modules="$bin/Modules"
fi
swiftc -target "$(uname -m)-apple-macosx15.0" -I "$modules" \
    docs/plans/report-design/render-samples.swift "${library[@]}" -o "$work/render"
"$work/render" "$root" "$work/export.json" docs/plans/report-design/samples
python3 docs/plans/report-design/verify-samples.py

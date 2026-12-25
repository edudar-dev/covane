#!/bin/bash
# Verifies a static Linux covane binary inside clean Alpine (musl) and Ubuntu (glibc)
# containers: checks CLI usage, report generation (including embedded web assets and
# JUnit XML parsing), unavailable output, history generation, and child-process
# subcommands (time, record).
#
#   scripts/release/verify-linux-binary.sh build/dist/covane
set -euo pipefail

usage="usage: verify-linux-binary.sh <path to linux covane binary>"
binary=${1:?$usage}
if [[ ! -f "$binary" ]]; then
    echo "verify-linux-binary.sh: binary not found: $binary" >&2
    exit 1
fi
binary=$(cd "$(dirname "$binary")" && pwd)/$(basename "$binary")
root=$(cd "$(dirname "$0")/../.." && pwd)

staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT

mkdir -p "$staging/src"
cat > "$staging/src/Sample.swift" <<'EOF'
func greet(_ name: String) -> String {
    if name.isEmpty { return "hello" }
    return "hello, \(name)"
}
EOF

cat > "$staging/export.json" <<'EOF'
{"data":[{"files":[{"filename":"/work/fixtures/src/Sample.swift","segments":[[1,38,1,true,true,false],[2,23,0,true,true,false],[2,39,1,false,false,false],[3,28,1,false,false,false],[4,2,0,false,false,false]],"branches":[],"expansions":[],"mcdc_records":[],"summary":{"branches":{"count":0,"covered":0,"notcovered":0,"percent":0},"functions":{"count":1,"covered":1,"percent":100},"instantiations":{"count":1,"covered":1,"percent":100},"lines":{"count":4,"covered":3,"percent":75},"mcdc":{"count":0,"covered":0,"notcovered":0,"percent":0},"regions":{"count":2,"covered":1,"notcovered":1,"percent":50}}}]}],"type":"llvm.coverage.json.export","version":"3.0.1"}
EOF

cp "$root/Tests/CovaneCoreTests/Fixtures/junit.xml" "$staging/junit.xml"

for image in alpine:latest ubuntu:24.04; do
    echo "Verifying $binary in $image..."
    docker run --rm \
        -v "$binary:/usr/local/bin/covane:ro" \
        -v "$staging:/work/fixtures:ro" \
        "$image" /bin/sh -eu -c '
            usage=$(covane 2>&1 || true)
            case "$usage" in
                *"usage: covane"*) ;;
                *) echo "unexpected usage output: $usage" >&2; exit 1 ;;
            esac

            covane --export /work/fixtures/export.json \
                --sources /work/fixtures/src \
                --junit unit=/work/fixtures/junit.xml \
                --output /tmp/site \
                --summary /tmp/summary.md \
                --commit abc1234 \
                --subject "Verify static build"

            for f in /tmp/site/index.html /tmp/site/report.css /tmp/site/totals.json /tmp/site/tests.html /tmp/summary.md; do
                test -s "$f" || { echo "missing or empty: $f" >&2; exit 1; }
            done
            grep -q "joinsComponents()" /tmp/site/tests.html
            grep -q "Sample.swift" /tmp/site/index.html

            covane unavailable \
                --reason "Tests failed" \
                --commit def5678 \
                --output /tmp/unavail
            test -s /tmp/unavail/index.html
            test -s /tmp/unavail/totals.json

            mkdir -p /tmp/runs/abc1234 /tmp/runs/def5678
            cp /tmp/site/totals.json /tmp/runs/abc1234/
            cp /tmp/unavail/totals.json /tmp/runs/def5678/
            covane history --runs /tmp/runs --output /tmp/history/index.html
            test -s /tmp/history/index.html

            covane time --output /tmp/timing.json --group unit -- sh -c "echo timed"
            test -s /tmp/timing.json
            grep -q "\"elapsedSeconds\"" /tmp/timing.json
            grep -q "\"unit\"" /tmp/timing.json

            covane record --output /tmp/recorded.xml --suite smoke --name pipe-check \
                -- sh -c "echo stdout-ok; echo stderr-ok >&2"
            test -s /tmp/recorded.xml
            grep -q "name=\"pipe-check\"" /tmp/recorded.xml
            grep -q "<system-out>stdout-ok" /tmp/recorded.xml
            grep -q "<system-err>stderr-ok" /tmp/recorded.xml
        '
    echo "Verified $binary in $image"
done

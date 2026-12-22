#!/bin/bash
# Generate a fresh local Covane report (including the History page) into
# build/preview/, serve it, open the default browser, and rebuild report.css
# whenever Sources/CovaneCore/Web/Styles/ changes.
#
# Usage:
#   ./scripts/preview-report.sh              # generate fresh report, port 8080
#   ./scripts/preview-report.sh --reuse      # skip tests/build, reuse build/preview/
#   ./scripts/preview-report.sh 9090         # custom port
#   ./scripts/preview-report.sh --reuse 9090
set -euo pipefail

reuse=false
port=8080

for arg in "$@"; do
    case "$arg" in
        --reuse)
            reuse=true
            ;;
        -h|--help)
            sed -n '2,10p' "$0" | sed 's/^# \?//'
            exit 0
            ;;
        *)
            port="$arg"
            ;;
    esac
done

root="$(git rev-parse --show-toplevel)"
cd "$root"

styles_dir="$root/Sources/CovaneCore/Web/Styles"
out_dir="$root/build/preview"
tests_dir="$out_dir/tests"
work="$(mktemp -d)"
server_pid=""

cleanup() {
    if [ -n "$server_pid" ]; then
        kill "$server_pid" 2>/dev/null || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [ ! -d "$styles_dir" ]; then
    echo "error: missing stylesheets at $styles_dir" >&2
    exit 1
fi

build_css() {
    local tmp
    tmp="$(mktemp)"
    cat "$styles_dir"/*.css > "$tmp"
    while IFS= read -r target; do
        cp "$tmp" "$target"
    done < <(find "$out_dir" -name report.css)
    rm -f "$tmp"
    echo "[$(date +%H:%M:%S)] updated report.css"
}

css_signature() {
    cat "$styles_dir"/*.css | cksum
}

run_id="$(git rev-parse --short=7 HEAD 2>/dev/null || echo preview)"
run_dir="$tests_dir/$run_id"

if [ "$reuse" = false ]; then
    echo "Building covane..."
    swift build -c release --product covane
    echo "Building tests with coverage..."
    swift build --build-tests --enable-code-coverage 2>&1 \
        | sed 's/LLVM Profile Error: Failed to write file "default\.profraw": Operation not permitted//g'
    echo "Running tests with coverage..."
    results_dir="$work/results"
    mkdir -p "$results_dir"
    if swift test --skip-build --enable-code-coverage --xunit-output "$results_dir/tests.xml" >"$work/test.log" 2>&1; then
        echo "Tests passed."
    else
        echo "Some tests failed (details in the Tests tab of the preview)."
    fi
    codecov_dir="$(dirname "$(swift test --show-codecov-path)")"
    if [ ! -f "$codecov_dir/default.profdata" ] && compgen -G "$codecov_dir/*.profraw" >/dev/null; then
        xcrun llvm-profdata merge -sparse "$codecov_dir"/*.profraw -o "$codecov_dir/default.profdata"
    fi
    echo "Seeding history runs from origin/covane-data (if available)..."
    mkdir -p "$tests_dir"
    if git rev-parse --verify origin/covane-data >/dev/null 2>&1; then
        git ls-tree --name-only origin/covane-data tests/ \
            | awk -F/ 'NF==2 && $2 != "index.html" && $2 != "report.css" { print $0 "/totals.json" }' \
            | xargs git archive origin/covane-data -- 2>/dev/null \
            | tar -x -C "$out_dir" || true
    fi
    echo "Generating report into build/preview/tests/$run_id/..."
    rm -rf "$run_dir"
    mkdir -p "$run_dir"
    if compgen -G "$results_dir/*.xml" >/dev/null; then
        .build/release/covane --output "$run_dir" --title covane --published "$out_dir" --junit "unit=$results_dir"
    else
        echo "note: no JUnit XML written; skipping tests.html (tail of test log:)"
        tail -n 10 "$work/test.log"
        .build/release/covane --output "$run_dir" --title covane --published "$out_dir"
    fi
    echo "Generating history page into build/preview/tests/index.html..."
    .build/release/covane history --runs "$tests_dir" --output "$tests_dir/index.html" --title covane
    printf '<!doctype html><meta charset="utf-8"><meta http-equiv="refresh" content="0; url=tests/%s/index.html"><title>covane</title>\n' "$run_id" > "$out_dir/index.html"
elif [ ! -f "$tests_dir/index.html" ]; then
    echo "error: $tests_dir/index.html not found; run without --reuse first" >&2
    exit 1
else
    # Pick the run directory to link to when reusing an existing preview.
    if [ ! -f "$run_dir/index.html" ]; then
        latest_dir="$(find "$tests_dir" -mindepth 1 -maxdepth 1 -type d | sort | tail -n 1 || true)"
        if [ -n "$latest_dir" ]; then
            run_id="$(basename "$latest_dir")"
            run_dir="$latest_dir"
        fi
    fi
fi

build_css

# Publish the bound port only after the server itself has successfully listened.
python3 - "$port" "$out_dir" "$work/port" <<'PY_SERVER' &
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import sys

port, directory, ready = sys.argv[1:]
handler = partial(SimpleHTTPRequestHandler, directory=directory)
with ThreadingHTTPServer(("127.0.0.1", int(port)), handler) as server:
    Path(ready).write_text(str(server.server_port))
    server.serve_forever()
PY_SERVER
server_pid=$!

server_stopped() {
    if wait "$server_pid"; then
        echo "error: preview server stopped unexpectedly" >&2
        exit 1
    else
        exit "$?"
    fi
}

while [ ! -s "$work/port" ]; do
    if ! kill -0 "$server_pid" 2>/dev/null; then
        server_stopped
    fi
    sleep 0.1
done

preview_url="http://127.0.0.1:$(cat "$work/port")/"
run_url="${preview_url}tests/$run_id/"
cat <<EOF
Preview server running at $preview_url

  Coverage:  ${run_url}index.html
  Tests:     ${run_url}tests.html
  History:   ${preview_url}tests/index.html

Watching Sources/CovaneCore/Web/Styles/*.css (Ctrl-C to stop)
EOF

if command -v open >/dev/null 2>&1; then
    open "${run_url}index.html" >/dev/null 2>&1 || true
elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "${run_url}index.html" >/dev/null 2>&1 || true
fi

# Poll both the styles and the server so a failed server always stops the preview.
last="$(css_signature)"
while kill -0 "$server_pid" 2>/dev/null; do
    sleep 1
    current="$(css_signature)"
    if [ "$current" != "$last" ]; then
        build_css
        last="$current"
    fi
done
server_stopped

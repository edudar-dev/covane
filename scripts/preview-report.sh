#!/bin/bash
# Generate a fresh local Covane report into build/preview/, serve it, open the
# default browser, and rebuild report.css whenever Sources/CovaneCore/Web/Styles/
# changes.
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
            sed -n '2,9p' "$0" | sed 's/^# \?//'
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
work="$(mktemp -d)"
server_pid=""

cleanup() {
    if [ -n "$server_pid" ]; then
        kill "$server_pid" 2>/dev/null || true
    fi
    rm -rf "$work"
}
trap cleanup EXIT INT TERM

if [ ! -d "$styles_dir" ]; then
    echo "error: missing stylesheets at $styles_dir" >&2
    exit 1
fi

build_css() {
    cat "$styles_dir"/*.css > "$out_dir/report.css"
    echo "[$(date +%H:%M:%S)] updated report.css"
}

css_signature() {
    cat "$styles_dir"/*.css | cksum
}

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
    echo "Generating report into build/preview/..."
    rm -rf "$out_dir"
    mkdir -p "$out_dir"
    if compgen -G "$results_dir/*.xml" >/dev/null; then
        .build/release/covane --output "$out_dir" --title covane --junit "unit=$results_dir"
    else
        echo "note: no JUnit XML written; skipping tests.html (tail of test log:)"
        tail -n 10 "$work/test.log"
        .build/release/covane --output "$out_dir" --title covane
    fi
elif [ ! -f "$out_dir/index.html" ]; then
    echo "error: $out_dir/index.html not found; run without --reuse first" >&2
    exit 1
fi

build_css

python3 -m http.server "$port" --bind 127.0.0.1 --directory "$out_dir" >/dev/null 2>&1 &
server_pid=$!

preview_url="http://127.0.0.1:$port/"
cat <<EOF
Preview server running at $preview_url

  Coverage:  ${preview_url}index.html
  Tests:     ${preview_url}tests.html

Watching Sources/CovaneCore/Web/Styles/*.css (Ctrl-C to stop)
EOF

if command -v open >/dev/null 2>&1; then
    open "$preview_url" >/dev/null 2>&1 || true
elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$preview_url" >/dev/null 2>&1 || true
fi

if command -v fswatch >/dev/null 2>&1; then
    fswatch -o "$styles_dir" | while read -r _; do
        build_css
    done
else
    last="$(css_signature)"
    while kill -0 "$server_pid" 2>/dev/null; do
        sleep 1
        current="$(css_signature)"
        if [ "$current" != "$last" ]; then
            last="$current"
            build_css
        fi
    done
fi

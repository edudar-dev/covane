#!/bin/bash
# Prints the totals.json of the newest run on the gh-pages branch that has coverage
# (D9), to pass to `covane --baseline`. Prints nothing when the checkout is missing or
# no published run has coverage: the report is then built without deltas.
#
#   scripts/pages-baseline.sh build/pages
set -euo pipefail

usage="usage: pages-baseline.sh <pages checkout>"
pages=${1:?$usage}

[ -d "$pages" ] || exit 0
runs=$("$(dirname "$0")/pages-runs.sh" "$pages")
while IFS= read -r totals; do
    [ -n "$totals" ] || continue
    # A run without coverage holds the reason under a top-level `unavailable` key (D8).
    if ! grep -q '^  "unavailable" :' "$totals"; then
        echo "$totals"
        exit 0
    fi
done <<< "$runs"

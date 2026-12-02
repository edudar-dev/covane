#!/bin/bash
# Lists the totals.json file of every run published on the gh-pages branch (D9), newest
# first by the date each file records, one path per line.
#
#   scripts/pages-runs.sh build/pages
#
# The argument is a checkout of the branch. A checkout without tests/ lists nothing.
set -euo pipefail

usage="usage: pages-runs.sh <pages checkout>"
pages=${1:?$usage}

# The date is an ISO 8601 UTC timestamp, so sorting the text sorts by time.
for totals in "$pages"/tests/*/totals.json; do
    [ -e "$totals" ] || continue
    date=$(sed -n 's/^  "date" : "\(.*\)",$/\1/p' "$totals")
    if [ -z "$date" ]; then
        echo "pages-runs.sh: $totals has no date" >&2
        exit 1
    fi
    printf '%s\t%s\n' "$date" "$totals"
done | sort -r | cut -f 2

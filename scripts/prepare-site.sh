#!/bin/bash
# Chooses the site CI publishes for a commit (D9): the report when the tests passed and
# the report was built, otherwise a page saying coverage is unavailable and why (D8), so
# the commit still gets its folder.
#
#   scripts/prepare-site.sh build/report/site build/publish success success
#
# The last two arguments are the outcomes of the test and report steps, as GitHub
# Actions names them (success, failure, skipped). The chosen site is written to the
# second argument, which is replaced.
set -euo pipefail

usage="usage: prepare-site.sh <report site> <publish folder> <tests outcome> <report outcome>"
report_site=${1:?$usage}
out=${2:?$usage}
tests_outcome=${3:?$usage}
report_outcome=${4:?$usage}
root=$(cd "$(dirname "$0")/.." && pwd)
covane=${COVANE:-$root/.build/release/covane}

# Names what failed, never where: the page is public.
reason=
if [ "$tests_outcome" = failure ]; then
    reason="The package tests failed"
elif [ "$tests_outcome" != success ]; then
    reason="The package tests did not run"
elif [ "$report_outcome" != success ]; then
    reason="The coverage report could not be built"
fi

rm -rf "$out"
if [ -z "$reason" ]; then
    mkdir -p "$out"
    cp -R "$report_site/." "$out"
    echo "Publishing the report from $report_site"
    exit 0
fi

# See test-report.sh for the empty-array form.
commit=()
if [ -n "${GITHUB_SHA:-}" ]; then
    commit=(--commit "${GITHUB_SHA:0:7}")
fi
subject=$(git -C "$root" log -1 --format=%s)
"$covane" unavailable --title "Covane" --output "$out" \
    --reason "$reason" --subject "$subject" ${commit[@]+"${commit[@]}"}
echo "Publishing an unavailable page: $reason"

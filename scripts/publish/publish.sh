#!/bin/bash
# Publishes a Covane report bundle (from `action.yml` / `scripts/setup/report.sh`) to a Git
# branch/ref, a local folder, or cloud object storage (`s3://`, `gs://`, `wasbs://`).
# Used by `scripts/publish/action.yml` for Classic `gh-pages` and cloud storage targets
# (mutually exclusive with `.github/workflows/publish.yml`).
#
# Settings, all from the environment:
#   COVANE_BUNDLE_DIR   directory containing site/, meta.json, junit/, timing.json
#                       (defaults to $RUNNER_TEMP/covane-report)
#   COVANE_PAGES_REF    optional --pages-ref override
#   COVANE_OUTPUT       optional --output folder or cloud URL override
#   COVANE_REMOTE       optional --remote override (requires --pages-ref or meta.json pagesRef)
#   COVANE_TITLE        optional --title override
#   GITHUB_REPOSITORY   optional owner/repo fallback for --title when meta.json lacks a title
set -euo pipefail

bundle_dir=${COVANE_BUNDLE_DIR:-${RUNNER_TEMP:+$RUNNER_TEMP/covane-report}}
if [[ -z "$bundle_dir" ]]; then
    echo "covane publish: set COVANE_BUNDLE_DIR (RUNNER_TEMP is not set)." >&2
    exit 1
fi

meta_file="$bundle_dir/meta.json"
meta_title=""
meta_pages_ref=""
meta_published=""
if [[ -f "$meta_file" ]]; then
    meta_title=$(jq -r '.title // ""' "$meta_file" 2>/dev/null | tr -d '\r' || true)
    meta_pages_ref=$(jq -r '.pagesRef // ""' "$meta_file" 2>/dev/null | tr -d '\r' || true)
    meta_published=$(jq -r '.published // ""' "$meta_file" 2>/dev/null | tr -d '\r' || true)
fi

publish_args=(publish --bundle "$bundle_dir")

if [[ -n "${COVANE_PAGES_REF:-}" ]]; then
    publish_args+=(--pages-ref "$COVANE_PAGES_REF")
fi

if [[ -n "${COVANE_OUTPUT:-}" ]]; then
    publish_args+=(--output "$COVANE_OUTPUT")
fi

if [[ -z "${COVANE_PAGES_REF:-}" && -z "${COVANE_OUTPUT:-}" && -z "$meta_pages_ref" && -z "$meta_published" ]]; then
    publish_args+=(--pages-ref covane-data)
fi

if [[ -n "${COVANE_REMOTE:-}" ]]; then
    publish_args+=(--remote "$COVANE_REMOTE")
fi

if [[ -n "${COVANE_TITLE:-}" ]]; then
    publish_args+=(--title "$COVANE_TITLE")
elif [[ -z "$meta_title" && -n "${GITHUB_REPOSITORY:-}" ]]; then
    publish_args+=(--title "${GITHUB_REPOSITORY#*/}")
fi

covane "${publish_args[@]}"

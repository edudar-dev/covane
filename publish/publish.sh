#!/bin/bash
# Reads meta.json from COVANE_BUNDLE_DIR and runs `covane publish`.
# Used by publish/action.yml.
#
# Settings, all from the environment:
#   COVANE_BUNDLE_DIR   directory containing site/, meta.json, junit/, timing.json
#   COVANE_PAGES_REF    optional --pages-ref override
#   COVANE_OUTPUT       optional --output folder or cloud URL override
#   COVANE_REMOTE       optional --remote override (passed only with --pages-ref)
#   COVANE_TITLE        optional --title override
#   GITHUB_REPOSITORY   optional owner/repo fallback for --title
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
meta_remote=""
tests_outcome="skipped"
report_outcome="skipped"
timing_rel=""

if [[ -f "$meta_file" ]]; then
    meta_title=$(jq -r '.title // ""' "$meta_file")
    meta_pages_ref=$(jq -r '.pagesRef // ""' "$meta_file")
    meta_published=$(jq -r '.published // ""' "$meta_file")
    meta_remote=$(jq -r '.remote // ""' "$meta_file")
    tests_outcome=$(jq -r '.testsOutcome // "skipped"' "$meta_file")
    report_outcome=$(jq -r '.reportOutcome // "skipped"' "$meta_file")
    timing_rel=$(jq -r '.timing // ""' "$meta_file")
fi

effective_title=${COVANE_TITLE:-$meta_title}
if [[ -z "$effective_title" && -n "${GITHUB_REPOSITORY:-}" ]]; then
    effective_title=${GITHUB_REPOSITORY#*/}
fi

effective_pages_ref=${COVANE_PAGES_REF:-$meta_pages_ref}
effective_output=${COVANE_OUTPUT:-$meta_published}
if [[ -z "$effective_pages_ref" && -z "$effective_output" ]]; then
    effective_pages_ref="covane-data"
fi
effective_remote=${COVANE_REMOTE:-$meta_remote}

publish_args=(
    publish
    --site "$bundle_dir/site"
    --tests-outcome "$tests_outcome"
    --report-outcome "$report_outcome"
)

if [[ -n "$effective_pages_ref" ]]; then
    publish_args+=(--pages-ref "$effective_pages_ref")
    if [[ -n "$effective_remote" ]]; then
        publish_args+=(--remote "$effective_remote")
    fi
fi

if [[ -n "$effective_output" ]]; then
    publish_args+=(--output "$effective_output")
fi

if [[ -n "$effective_title" ]]; then
    publish_args+=(--title "$effective_title")
fi

if [[ -f "$meta_file" ]]; then
    while IFS= read -r label && IFS= read -r rel_path; do
        [[ -n "$rel_path" ]] || continue
        full_path="$bundle_dir/$rel_path"
        [[ -e "$full_path" ]] || continue
        if [[ -n "$label" ]]; then
            publish_args+=(--junit "$label=$full_path")
        else
            publish_args+=(--junit "$full_path")
        fi
    done < <(jq -r '.junit[]? | (.label // ""), .path' "$meta_file")
fi

if [[ -n "$timing_rel" && -f "$bundle_dir/$timing_rel" ]]; then
    publish_args+=(--test-timing "$bundle_dir/$timing_rel")
fi

covane "${publish_args[@]}"

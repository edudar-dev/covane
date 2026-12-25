#!/bin/bash
# Generates the Covane report site, writes `meta.json`, and bundles JUnit/timing files
# into `COVANE_BUNDLE_DIR` for `actions/upload-artifact` (DECISIONS.md D9).
#
# When to use:
#   Called by the root `action.yml` inside a CI `test` job so the downstream publish step
#   (`publish.yml` or `scripts/publish/action.yml`) can run `covane publish --bundle`.
#
# Settings, all from the environment:
#   COVANE_BUNDLE_DIR     destination directory for site/, meta.json, junit/, timing.json
#   COVANE_EXPORT         optional --export path
#   COVANE_PACKAGE_PATH   optional --package-path folder
#   COVANE_SOURCES        optional --sources entries (single, comma-, or newline-separated)
#   COVANE_JUNIT          optional --junit entries (single or newline-separated)
#   COVANE_TEST_TIMING    optional --test-timing JSON path
#   COVANE_TITLE          optional --title text
#   COVANE_PAGES_REF      optional --pages-ref name/ref
#   COVANE_PUBLISHED      optional --published folder/url (takes precedence over pages-ref)
#   COVANE_REMOTE         optional --remote name (passed only with --pages-ref)
#   COVANE_TESTS_OUTCOME  test step outcome: success, failure, skipped, or cancelled
#   GITHUB_REPOSITORY     optional owner/repo fallback for --title
#   GITHUB_STEP_SUMMARY   optional --summary path
#   GITHUB_OUTPUT         optional GitHub Actions output file
set -euo pipefail

bundle_dir=${COVANE_BUNDLE_DIR:-${RUNNER_TEMP:+$RUNNER_TEMP/covane}}
if [[ -z "$bundle_dir" ]]; then
    echo "covane report: set COVANE_BUNDLE_DIR (RUNNER_TEMP is not set)." >&2
    exit 1
fi

tests_outcome=${COVANE_TESTS_OUTCOME:-success}
case "$tests_outcome" in
    success|failure|skipped|cancelled) ;;
    *)
        echo "covane report: invalid tests-outcome '$tests_outcome' (expected success, failure, skipped, or cancelled)." >&2
        exit 1
        ;;
esac

rm -rf "$bundle_dir"
mkdir -p "$bundle_dir"
site_dir="$bundle_dir/site"

covane_args=(--output "$site_dir")

if [[ -n "${COVANE_EXPORT:-}" ]]; then
    covane_args+=(--export "$COVANE_EXPORT")
fi

if [[ -n "${COVANE_PACKAGE_PATH:-}" ]]; then
    covane_args+=(--package-path "$COVANE_PACKAGE_PATH")
fi

if [[ -n "${COVANE_SOURCES:-}" ]]; then
    while IFS= read -r line; do
        line=${line#"${line%%[![:space:]]*}"}
        line=${line%"${line##*[![:space:]]}"}
        [[ -n "$line" ]] || continue
        covane_args+=(--sources "$line")
    done < <(printf '%s\n' "$COVANE_SOURCES" | tr -d '\r' | tr ',' '\n')
fi

effective_title=${COVANE_TITLE:-}
if [[ -z "$effective_title" && -n "${GITHUB_REPOSITORY:-}" ]]; then
    effective_title=${GITHUB_REPOSITORY#*/}
fi
if [[ -n "$effective_title" ]]; then
    covane_args+=(--title "$effective_title")
fi

meta_pages_ref=""
meta_remote=""
if [[ -n "${COVANE_PUBLISHED:-}" ]]; then
    covane_args+=(--published "$COVANE_PUBLISHED")
elif [[ -n "${COVANE_PAGES_REF:-}" ]]; then
    covane_args+=(--pages-ref "$COVANE_PAGES_REF")
    meta_pages_ref="$COVANE_PAGES_REF"
    if [[ -n "${COVANE_REMOTE:-}" ]]; then
        covane_args+=(--remote "$COVANE_REMOTE")
        meta_remote="$COVANE_REMOTE"
    fi
fi

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    covane_args+=(--summary "$GITHUB_STEP_SUMMARY")
fi

junit_inputs=()
if [[ -n "${COVANE_JUNIT:-}" ]]; then
    while IFS= read -r line; do
        line=${line#"${line%%[![:space:]]*}"}
        line=${line%"${line##*[![:space:]]}"}
        [[ -n "$line" ]] || continue
        junit_inputs+=("$line")
        covane_args+=(--junit "$line")
    done < <(printf '%s\n' "$COVANE_JUNIT" | tr -d '\r')
fi

if [[ -n "${COVANE_TEST_TIMING:-}" ]]; then
    covane_args+=(--test-timing "$COVANE_TEST_TIMING")
fi

report_outcome="skipped"
if [[ "$tests_outcome" == "success" || "$tests_outcome" == "failure" ]]; then
    if covane "${covane_args[@]}"; then
        report_outcome="success"
    else
        report_outcome="failure"
    fi
fi

junit_entries_file=$(mktemp "$bundle_dir/junit-entries.XXXXXX")
trap 'rm -f "$junit_entries_file"' EXIT

junit_index=0
for entry in "${junit_inputs[@]+"${junit_inputs[@]}"}"; do
    if [[ "$entry" == *=* ]]; then
        label=${entry%%=*}
        src_path=${entry#*=}
    else
        label=""
        src_path=$entry
    fi

    if [[ -f "$src_path" ]]; then
        dest_dir="$bundle_dir/junit/$junit_index"
        mkdir -p "$dest_dir"
        cp "$src_path" "$dest_dir/"
        base_name=$(basename "$src_path")
        rel_path="junit/$junit_index/$base_name"
        jq -cn --arg label "$label" --arg path "$rel_path" \
            '{label: (if $label == "" then null else $label end), path: $path}' >> "$junit_entries_file"
        junit_index=$((junit_index + 1))
    elif [[ -d "$src_path" ]]; then
        mkdir -p "$bundle_dir/junit"
        dest_dir="$bundle_dir/junit/$junit_index"
        cp -RL "$src_path" "$dest_dir"
        rel_path="junit/$junit_index"
        jq -cn --arg label "$label" --arg path "$rel_path" \
            '{label: (if $label == "" then null else $label end), path: $path}' >> "$junit_entries_file"
        junit_index=$((junit_index + 1))
    else
        echo "covane report: warning: junit path not found, skipping bundle: $src_path" >&2
    fi
done

timing_rel=""
if [[ -n "${COVANE_TEST_TIMING:-}" ]]; then
    if [[ -f "$COVANE_TEST_TIMING" ]]; then
        cp "$COVANE_TEST_TIMING" "$bundle_dir/timing.json"
        timing_rel="timing.json"
    else
        echo "covane report: warning: test-timing file not found, skipping bundle: $COVANE_TEST_TIMING" >&2
    fi
fi

junit_json=$(jq -s '.' "$junit_entries_file")
jq -n \
    --arg title "$effective_title" \
    --arg pagesRef "$meta_pages_ref" \
    --arg published "${COVANE_PUBLISHED:-}" \
    --arg remote "$meta_remote" \
    --arg testsOutcome "$tests_outcome" \
    --arg reportOutcome "$report_outcome" \
    --argjson junit "$junit_json" \
    --arg timing "$timing_rel" \
    '{
        title: (if $title == "" then null else $title end),
        pagesRef: (if $pagesRef == "" then null else $pagesRef end),
        published: (if $published == "" then null else $published end),
        remote: (if $remote == "" then null else $remote end),
        testsOutcome: $testsOutcome,
        reportOutcome: $reportOutcome,
        junit: $junit,
        timing: (if $timing == "" then null else $timing end)
    }' > "$bundle_dir/meta.json"

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    {
        echo "site-path=$site_dir"
        echo "report-outcome=$report_outcome"
        echo "tests-outcome=$tests_outcome"
    } >> "$GITHUB_OUTPUT"
fi

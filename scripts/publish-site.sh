#!/bin/bash
# Publishes one commit's site on the gh-pages branch (D9): adds it as tests/<commit>/,
# removes the oldest runs past the keep limit, rewrites tests/index.html (the list of
# runs), makes the site root redirect to tests/, then commits as the github-actions bot
# and pushes.
#
#   scripts/publish-site.sh build/pages build/publish "$GITHUB_SHA" [<runs to keep>]
#
# The first argument is a checkout of the gh-pages branch with credentials that can
# push; the script resets it to the remote's branch if the first push is rejected, so
# it must be a scratch checkout. The second is the site to publish, from
# prepare-site.sh. The commit is shortened to 7 characters, as the report's headline
# shows it. The default for the last argument is 100, the newest runs by date.
set -euo pipefail

readonly default_runs_to_keep=100
readonly short_commit_length=7
readonly branch=gh-pages
readonly bot_name="github-actions[bot]"
readonly bot_email="41898282+github-actions[bot]@users.noreply.github.com"

usage="usage: publish-site.sh <pages checkout> <site folder> <commit> [<runs to keep>]"
pages=${1:?$usage}
site=${2:?$usage}
commit=${3:?$usage}
runs_to_keep=${4:-$default_runs_to_keep}
root=$(cd "$(dirname "$0")/.." && pwd)
covane=${COVANE:-$root/.build/release/covane}
short_commit=${commit:0:$short_commit_length}

if [ ! -d "$pages/.git" ]; then
    echo "publish-site.sh: $pages is not a checkout; does the $branch branch exist?" >&2
    exit 1
fi
if [ ! -f "$site/totals.json" ]; then
    echo "publish-site.sh: $site has no totals.json, so it isn't a site" >&2
    exit 1
fi

# Rewrites the working tree of the checkout; commits nothing.
stage_site() {
    local run_folder="$pages/tests/$short_commit"
    rm -rf "$run_folder"
    mkdir -p "$run_folder"
    cp -R "$site/." "$run_folder"

    "$root/scripts/pages-runs.sh" "$pages" | tail -n +$((runs_to_keep + 1)) |
        while IFS= read -r totals; do
            rm -rf "$(dirname "$totals")"
        done

    "$covane" history --runs "$pages/tests" \
        --output "$pages/tests/index.html" --title "Covane"

    # Jekyll would otherwise process the branch.
    touch "$pages/.nojekyll"
    cat > "$pages/index.html" <<'HTML'
<!doctype html>
<meta charset="utf-8">
<title>Covane</title>
<meta http-equiv="refresh" content="0; url=tests/">
<a href="tests/">Test and coverage reports</a>
HTML
}

# Returns success when a commit was made.
commit_site() {
    git -C "$pages" add -A
    if git -C "$pages" diff --cached --quiet; then
        echo "Nothing changed on $branch"
        return 1
    fi
    git -C "$pages" -c user.name="$bot_name" -c user.email="$bot_email" \
        commit -q -m "Publish the report for $short_commit"
}

stage_site
commit_site || exit 0
if git -C "$pages" push -q origin "HEAD:$branch"; then
    echo "Published $short_commit"
    exit 0
fi

# Another run pushed first. Replaying on top of its tests/index.html would conflict, so
# start again from the remote's branch and rebuild everything.
echo "Push rejected; starting again from the remote's $branch"
git -C "$pages" fetch -q origin "$branch"
git -C "$pages" reset -q --hard FETCH_HEAD
stage_site
commit_site || exit 0
git -C "$pages" push -q origin "HEAD:$branch"
echo "Published $short_commit"

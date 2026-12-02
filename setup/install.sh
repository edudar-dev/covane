#!/bin/bash
# Installs the Covane release for a version and puts `covane` on the PATH of the
# following steps of a GitHub Actions job (D9). Used by setup/action.yml.
#
# Settings, all from the environment:
#   COVANE_VERSION      the version to install, such as 0.4.0 or v0.4.0 (preferred)
#   COVANE_ACTION_REF   the Action's own ref, such as v0.4.0; used when no version is given
#   COVANE_INSTALL_DIR  where to unpack; defaults to $RUNNER_TEMP
#   COVANE_RELEASE_URL  where the assets are downloaded from; defaults to the GitHub
#                       release of that version (a way to test against a folder)
#   GITHUB_PATH         the file Actions reads PATH additions from; skipped when unset
#   GH_TOKEN            with `gh` installed, downloads through `gh release download`
set -euo pipefail

repository="edudar/covane"
version_pattern='^[0-9]+\.[0-9]+\.[0-9]+$'

fail() {
    echo "covane setup: $1" >&2
    exit 1
}

[[ "$(uname -s)" == "Darwin" ]] || fail "Covane runs on macOS only; use a macOS runner."

requested=${COVANE_VERSION:-${COVANE_ACTION_REF:-}}
version=${requested#v}
if ! [[ "$version" =~ $version_pattern ]]; then
    fail "\"$requested\" is not a version like 0.4.0. Use the Action by a release tag (edudar/covane/setup@v0.4.0) or pass the \`version\` input."
fi

install_dir=${COVANE_INSTALL_DIR:-${RUNNER_TEMP:-}}
[[ -n "$install_dir" ]] || fail "set COVANE_INSTALL_DIR (RUNNER_TEMP is not set)."
mkdir -p "$install_dir"

bundle="covane-$version.artifactbundle"
downloads=$(mktemp -d "$install_dir/covane-download.XXXXXX")
trap 'rm -rf "$downloads"' EXIT

download() {
    local asset=$1
    if [[ -n "${COVANE_RELEASE_URL:-}" ]]; then
        curl -fsSL "$COVANE_RELEASE_URL/$asset" -o "$downloads/$asset"
    elif [[ -n "${GH_TOKEN:-}" ]] && command -v gh > /dev/null; then
        gh release download "v$version" --repo "$repository" --pattern "$asset" --dir "$downloads"
    else
        curl -fsSL "https://github.com/$repository/releases/download/v$version/$asset" \
            -o "$downloads/$asset"
    fi
}

for asset in "$bundle.zip" "$bundle.zip.sha256"; do
    download "$asset" || fail "could not download $asset of release v$version."
done

# The checksum file names the zip without a folder, so check from where it was saved.
(cd "$downloads" && shasum -a 256 -c "$bundle.zip.sha256") \
    || fail "the checksum of $bundle.zip does not match; nothing was installed."

rm -rf "${install_dir:?}/$bundle"
unzip -q "$downloads/$bundle.zip" -d "$install_dir"
bin_dir="$install_dir/$bundle/covane-$version-macos/bin"
[[ -x "$bin_dir/covane" ]] || fail "$bundle.zip does not hold covane-$version-macos/bin/covane."

if [[ -n "${GITHUB_PATH:-}" ]]; then
    echo "$bin_dir" >> "$GITHUB_PATH"
fi

echo "Installed Covane $version in $bin_dir"

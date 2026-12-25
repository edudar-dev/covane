#!/bin/bash
# Installs the Covane release for a version, verifies its SHA-256 checksum, and puts
# `covane` on PATH for subsequent steps in a GitHub Actions job (DECISIONS.md D9).
#
# When to use:
#   Called by `scripts/setup/action.yml`, `scripts/publish/action.yml`, and the root `action.yml`. Not
#   intended as a standalone user installer (use `https://covane.edudar.dev/install.sh` for
#   local installs).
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

repository="edudar-dev/covane"
version_pattern='^[0-9]+\.[0-9]+\.[0-9]+$'

fail() {
    echo "covane setup: $1" >&2
    exit 1
}

os=$(uname -s)
arch=$(uname -m)
case "$os" in
    Darwin)
        case "$arch" in
            arm64) target="macos-arm64" ;;
            x86_64) target="macos-x64" ;;
            *) fail "unsupported macOS architecture: $arch." ;;
        esac
        ext="tar.gz"
        binary="covane"
        ;;
    Linux)
        case "$arch" in
            x86_64|amd64) target="linux-x64" ;;
            aarch64|arm64) target="linux-arm64" ;;
            *) fail "unsupported Linux architecture: $arch." ;;
        esac
        ext="tar.gz"
        binary="covane"
        ;;
    MINGW*|MSYS*|CYGWIN*)
        case "$arch" in
            x86_64|amd64) target="windows-x64" ;;
            *) fail "unsupported Windows architecture: $arch." ;;
        esac
        ext="zip"
        binary="covane.exe"
        ;;
    *)
        fail "unsupported operating system: $os."
        ;;
esac

requested=${COVANE_VERSION:-${COVANE_ACTION_REF:-}}
version=${requested#v}
if ! [[ "$version" =~ $version_pattern ]]; then
    fail "\"$requested\" is not a version like 0.4.0. Use the Action by a release tag (edudar-dev/covane/scripts/setup@v0.4.0) or pass the \`version\` input."
fi

install_dir=${COVANE_INSTALL_DIR:-${RUNNER_TEMP:-}}
[[ -n "$install_dir" ]] || fail "set COVANE_INSTALL_DIR (RUNNER_TEMP is not set)."
mkdir -p "$install_dir"

archive="covane-$version-$target.$ext"
checksums="SHA256SUMS.txt"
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

for asset in "$archive" "$checksums"; do
    download "$asset" || fail "could not download $asset of release v$version."
done

expected_line=$(tr -d '\r' < "$downloads/$checksums" | awk -v name="$archive" '
    NF >= 2 {
        file = $2
        sub(/^\*/, "", file)
        sub(/^\.\//, "", file)
        if (file == name) { print $1 "  " name; exit }
    }
')
[[ -n "$expected_line" ]] || fail "$checksums does not list $archive."
printf '%s\n' "$expected_line" > "$downloads/target.sha256"

if command -v shasum > /dev/null; then
    (cd "$downloads" && shasum -a 256 -c target.sha256) \
        || fail "the checksum of $archive does not match; nothing was installed."
elif command -v sha256sum > /dev/null; then
    (cd "$downloads" && sha256sum -c target.sha256) \
        || fail "the checksum of $archive does not match; nothing was installed."
else
    fail "neither shasum nor sha256sum is available."
fi

bin_dir="$install_dir/covane-$version-$target"
rm -rf "$bin_dir"
mkdir -p "$bin_dir"

if [[ "$ext" == "tar.gz" ]]; then
    tar -xzf "$downloads/$archive" -C "$bin_dir"
else
    if command -v unzip > /dev/null; then
        unzip -q "$downloads/$archive" -d "$bin_dir"
    else
        tar -xf "$downloads/$archive" -C "$bin_dir"
    fi
fi

[[ -e "$bin_dir/$binary" ]] || fail "$archive does not hold $binary."
if [[ "$os" != MINGW* && "$os" != MSYS* && "$os" != CYGWIN* ]]; then
    chmod +x "$bin_dir/$binary"
fi

if [[ -n "${GITHUB_PATH:-}" ]]; then
    if command -v cygpath > /dev/null; then
        cygpath -w "$bin_dir" >> "$GITHUB_PATH"
    else
        echo "$bin_dir" >> "$GITHUB_PATH"
    fi
fi

echo "Installed Covane $version in $bin_dir"

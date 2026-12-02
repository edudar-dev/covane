#!/bin/sh
# Installs a Covane release on macOS:
#
#   install.sh [--version 0.4.0] [--dir ~/.local/bin]
#
# Without --version (or COVANE_VERSION) it installs the latest release.
# COVANE_RELEASES_URL replaces the GitHub releases address (used by the tests).
set -eu

usage="usage: install.sh [--version <version, such as 0.4.0>] [--dir <folder>]"
releases_url=${COVANE_RELEASES_URL:-https://github.com/edudar/covane/releases}

fail() {
    echo "covane install: $1" >&2
    exit "${2:-1}"
}

latest_version() {
    # The /latest address redirects to the newest release's tag, with no API rate limit.
    page=$(curl -fsSL -o /dev/null -w '%{url_effective}' "$releases_url/latest") \
        || fail "could not find the latest release at $releases_url/latest."
    echo "${page##*/}"
}

# Everything runs from main, called on the last line, so a download cut short while
# piped into sh runs nothing.
main() {
    requested=${COVANE_VERSION:-}
    target=
    while [ $# -gt 0 ]; do
        case $1 in
        --version) [ $# -ge 2 ] || fail "$usage" 64; requested=$2; shift 2 ;;
        --dir) [ $# -ge 2 ] || fail "$usage" 64; target=$2; shift 2 ;;
        --help) echo "$usage"; return ;;
        *) fail "$usage" 64 ;;
        esac
    done
    [ "$(uname -s)" = Darwin ] || fail "Covane runs on macOS only."
    [ -n "$target" ] || target=${HOME:?}/.local/bin

    [ -n "$requested" ] || requested=$(latest_version)
    version=${requested#v}
    printf '%s\n' "$version" | grep -Eqx '[0-9]+\.[0-9]+\.[0-9]+' \
        || fail "\"$requested\" is not a version like 0.4.0." 64

    bundle="covane-$version.artifactbundle"
    downloads=$(mktemp -d "${TMPDIR:-/tmp}/covane-install.XXXXXX")
    trap 'rm -rf "$downloads"' EXIT
    for asset in "$bundle.zip" "$bundle.zip.sha256"; do
        curl -fsSL "$releases_url/download/v$version/$asset" -o "$downloads/$asset" \
            || fail "could not download $asset of release v$version."
    done

    # Compared here rather than with `shasum -c`, which checks whatever file is named.
    expected=$(awk '{ print $1; exit }' "$downloads/$bundle.zip.sha256")
    actual=$(shasum -a 256 "$downloads/$bundle.zip" | awk '{ print $1 }')
    [ "$actual" = "$expected" ] \
        || fail "the checksum of $bundle.zip does not match; nothing was installed."

    binary="$bundle/covane-$version-macos/bin/covane"
    unzip -q "$downloads/$bundle.zip" "$binary" -d "$downloads" \
        || fail "$bundle.zip does not hold $binary."
    mkdir -p "$target"
    # Moved into place in one step, so a covane that is running is never half written.
    cp "$downloads/$binary" "$target/.covane.new"
    chmod 755 "$target/.covane.new"
    mv -f "$target/.covane.new" "$target/covane"

    echo "Installed Covane $version in $target"
    case ":$PATH:" in
    *":$target:"*) ;;
    *) echo "Add $target to your PATH to run covane by name." ;;
    esac
}

main "$@"

#!/bin/bash
# Packages per-target release archives (.tar.gz for macOS/Linux, .zip for Windows) from
# built binaries under <dist folder>/dist-<target> into <output folder>:
#
#   scripts/release/package-archives.sh 0.1.0 build/dist build/release
#
# Any target whose dist folder is absent is skipped, so the script can also package a
# single-target local build.
set -euo pipefail

usage="usage: package-archives.sh <version, such as 0.1.0> <dist folder> <output folder>"
version=${1:?$usage}
dist=${2:?$usage}
out=${3:?$usage}
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "package-archives.sh: $version is not a version like 0.1.0" >&2
    exit 64
fi

root=$(cd "$(dirname "$0")/../.." && pwd)
mkdir -p "$out"
out=$(cd "$out" && pwd)
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT

packaged=0

package_unix_target() {
    local target=$1
    local binary_path=$2
    local stage="$staging/$target"
    mkdir -p "$stage"
    cp "$binary_path" "$stage/covane"
    chmod +x "$stage/covane"
    cp "$root/LICENSE" "$root/README.md" "$stage/"
    local archive="$out/covane-$version-$target.tar.gz"
    COPYFILE_DISABLE=1 tar -C "$stage" -czf "$archive" .
    packaged=$((packaged + 1))
    echo "Wrote $archive"
}

if [[ -f "$dist/dist-macos/covane" ]]; then
    for target in macos-arm64 macos-x64; do
        package_unix_target "$target" "$dist/dist-macos/covane"
    done
fi

for target in linux-x64 linux-arm64; do
    if [[ -f "$dist/dist-$target/covane" ]]; then
        package_unix_target "$target" "$dist/dist-$target/covane"
    fi
done

if [[ -f "$dist/dist-windows-x64/covane.exe" ]]; then
    win_stage="$staging/windows-x64"
    mkdir -p "$win_stage"
    cp "$dist/dist-windows-x64/"* "$win_stage/"
    cp "$root/LICENSE" "$root/README.md" "$win_stage/"
    win_archive="$out/covane-$version-windows-x64.zip"
    rm -f "$win_archive"
    (cd "$win_stage" && zip -q -r "$win_archive" .)
    packaged=$((packaged + 1))
    echo "Wrote $win_archive"
fi

if (( packaged == 0 )); then
    echo "package-archives.sh: no built binaries found under $dist" >&2
    exit 1
fi

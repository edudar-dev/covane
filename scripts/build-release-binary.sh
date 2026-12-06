#!/bin/bash
# Builds and verifies the release binary for one target and copies it (plus any runtime
# DLLs on Windows) into <output folder>:
#
#   scripts/build-release-binary.sh macos build/dist
#   scripts/build-release-binary.sh linux-x64 build/dist
#   scripts/build-release-binary.sh windows-x64 build/dist
set -euo pipefail

usage="usage: build-release-binary.sh <macos|linux-x64|linux-arm64|windows-x64> <output folder>"
target=${1:?$usage}
out=${2:?$usage}
root=$(cd "$(dirname "$0")/.." && pwd)

case "$target" in
    macos)
        swift build -c release --arch arm64 --arch x86_64 --product covane --package-path "$root"
        bin_path=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path --package-path "$root")
        binary="$bin_path/covane"
        archs=$(lipo -archs "$binary")
        [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || { echo "archs: $archs" >&2; exit 1; }
        binary_name="covane"
        ;;
    linux-x64|linux-arm64)
        swift build -c release --static-swift-stdlib --product covane --package-path "$root"
        bin_path=$(swift build -c release --static-swift-stdlib --show-bin-path --package-path "$root")
        binary="$bin_path/covane"
        binary_name="covane"
        ;;
    windows-x64)
        swift build -c release --static-swift-stdlib --product covane --package-path "$root"
        bin_path=$(swift build -c release --static-swift-stdlib --show-bin-path --package-path "$root")
        binary="$bin_path/covane.exe"
        binary_name="covane.exe"
        ;;
    *)
        echo "build-release-binary.sh: unknown target '$target'" >&2
        exit 64
        ;;
esac

usage_output=$("$binary" 2>&1 || true)
[[ "$usage_output" == *"usage: covane"* ]] || { echo "$usage_output" >&2; exit 1; }

if [[ "$target" == linux-* ]] && command -v ldd > /dev/null; then
    ldd_output=$(ldd "$binary")
    echo "$ldd_output"
    if [[ "$ldd_output" == *"not found"* ]]; then
        echo "build-release-binary.sh: missing shared library for $binary" >&2
        exit 1
    fi
elif [[ "$target" == windows-* ]] && command -v llvm-readobj > /dev/null; then
    llvm-readobj --coff-imports "$binary" | grep -E 'Name:|^\s*$' || true
fi

mkdir -p "$out"
cp "$binary" "$out/$binary_name"
if [[ "$target" == windows-* ]]; then
    find "$bin_path" -maxdepth 1 -name '*.dll' -exec cp {} "$out/" \;
fi

echo "Built and verified $out/$binary_name"

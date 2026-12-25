#!/bin/bash
# Builds and verifies the release binary for one target and copies it into <output folder>:
#
#   scripts/release/build-release-binary.sh macos build/dist
#   scripts/release/build-release-binary.sh linux-x64 build/dist
#   scripts/release/build-release-binary.sh windows-x64 build/dist
set -euo pipefail

usage="usage: build-release-binary.sh <macos|linux-x64|linux-arm64|windows-x64> <output folder>"
target=${1:?$usage}
out=${2:?$usage}
root=$(cd "$(dirname "$0")/../.." && pwd)

case "$target" in
    macos)
        # One build per architecture with the native build system: a universal build
        # fails to resolve the build tool plugin on Swift 6.3.
        slices=()
        for arch in arm64 x86_64; do
            flags=(-c release --build-system native --triple "$arch-apple-macosx12.0"
                --scratch-path "$root/.build/release-$arch" --package-path "$root")
            swift build "${flags[@]}" --product covane
            slices+=("$(swift build "${flags[@]}" --show-bin-path)/covane")
        done
        binary="$root/.build/covane-universal"
        lipo -create "${slices[@]}" -output "$binary"
        archs=$(lipo -archs "$binary")
        [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || { echo "archs: $archs" >&2; exit 1; }
        binary_name="covane"
        ;;
    linux-x64|linux-arm64)
        case "$target" in
            linux-x64) swift_sdk="x86_64-swift-linux-musl" ;;
            linux-arm64) swift_sdk="aarch64-swift-linux-musl" ;;
        esac
        flags=(-c release --swift-sdk "$swift_sdk" --package-path "$root")
        swift build "${flags[@]}" --product covane
        bin_path=$(swift build "${flags[@]}" --show-bin-path)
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

if [[ "$target" == linux-* ]]; then
    if command -v readelf > /dev/null; then
        program_headers=$(readelf -l "$binary")
        dynamic_section=$(readelf -d "$binary")
        interp=$(printf '%s\n' "$program_headers" | grep -E '^[[:space:]]*INTERP\b' || true)
        needed=$(printf '%s\n' "$dynamic_section" | grep '(NEEDED)' || true)
        if [[ -n "$interp" || -n "$needed" ]]; then
            echo "build-release-binary.sh: expected static Linux binary without PT_INTERP or DT_NEEDED:" >&2
            printf '%s\n%s\n' "$interp" "$needed" >&2
            exit 1
        fi
    elif command -v ldd > /dev/null; then
        ldd_output=$(ldd "$binary" 2>&1 || true)
        echo "$ldd_output"
        if [[ "$ldd_output" != *"statically linked"* && "$ldd_output" != *"not a dynamic executable"* ]]; then
            echo "build-release-binary.sh: expected static Linux binary for $binary" >&2
            exit 1
        fi
    fi
elif [[ "$target" == windows-* ]] && command -v llvm-readobj > /dev/null; then
    imports=$(llvm-readobj --coff-imports "$binary" | awk '/^\s*Name:/ { print $2 }')
    echo "$imports"
    unexpected=$(printf '%s\n' "$imports" | grep -Evi '^(kernel32|advapi32|ws2_32|bcrypt|bcryptprimitives|crypt32|shell32|user32|ole32|rpcrt4|ntdll|dbghelp|iphlpapi|userenv|secur32|synchronization|psapi|shlwapi|winhttp|winmm|vcruntime[0-9_]*|msvcp[0-9_]*|ucrtbase|api-ms-win-.*|ext-ms-win-.*)\.dll$' || true)
    if [[ -n "$unexpected" ]]; then
        echo "build-release-binary.sh: unexpected non-system DLL imports:" >&2
        echo "$unexpected" >&2
        exit 1
    fi
fi

mkdir -p "$out"
cp "$binary" "$out/$binary_name"

echo "Built and verified $out/$binary_name"

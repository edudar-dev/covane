#!/bin/bash
# Builds or assembles the SwiftPM artifact bundle for one version:
#
#   scripts/release/package-release.sh 0.1.0 build/release
#
# Writes covane-0.1.0.artifactbundle.zip and its .sha256 into the output folder.
# When COVANE_MACOS_BINARY, COVANE_LINUX_X64_BINARY, or COVANE_LINUX_ARM64_BINARY are
# set, packages those prebuilt binaries without invoking `swift build`. Otherwise builds
# the universal macOS binary locally.
set -euo pipefail

usage="usage: package-release.sh <version, such as 0.1.0> <output folder>"
version=${1:?$usage}
out=${2:?$usage}
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "package-release.sh: $version is not a version like 0.1.0" >&2
    exit 64
fi
root=$(cd "$(dirname "$0")/../.." && pwd)
bundle_name="covane-$version.artifactbundle"

macos_bin="${COVANE_MACOS_BINARY:-}"
linux_x64_bin="${COVANE_LINUX_X64_BINARY:-}"
linux_arm64_bin="${COVANE_LINUX_ARM64_BINARY:-}"

if [[ -z "$macos_bin" && -z "$linux_x64_bin" && -z "$linux_arm64_bin" ]]; then
    swift build -c release --arch arm64 --arch x86_64 --package-path "$root"
    macos_bin="$(swift build -c release --arch arm64 --arch x86_64 --package-path "$root" \
        --show-bin-path)/covane"
fi

mkdir -p "$out"
out=$(cd "$out" && pwd)
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
bundle="$staging/$bundle_name"
mkdir -p "$bundle"
cp "$root/LICENSE" "$bundle/"

variants_json=""
add_variant() {
    local variant_dir=$1
    local binary_path=$2
    local triples_json=$3
    mkdir -p "$bundle/$variant_dir/bin"
    cp "$binary_path" "$bundle/$variant_dir/bin/covane"
    chmod +x "$bundle/$variant_dir/bin/covane"
    local entry
    entry=$(cat <<ENTRY
        {
          "path": "$variant_dir/bin/covane",
          "supportedTriples": $triples_json
        }
ENTRY
)
    if [[ -n "$variants_json" ]]; then
        variants_json="$variants_json,
$entry"
    else
        variants_json="$entry"
    fi
}

if [[ -n "$macos_bin" ]]; then
    add_variant "covane-$version-macos" "$macos_bin" \
        '["arm64-apple-macosx", "x86_64-apple-macosx"]'
fi
if [[ -n "$linux_x64_bin" ]]; then
    add_variant "covane-$version-linux-x64" "$linux_x64_bin" \
        '["x86_64-unknown-linux-gnu", "x86_64-unknown-linux-musl"]'
fi
if [[ -n "$linux_arm64_bin" ]]; then
    add_variant "covane-$version-linux-arm64" "$linux_arm64_bin" \
        '["aarch64-unknown-linux-gnu", "aarch64-unknown-linux-musl"]'
fi

cat > "$bundle/info.json" <<EOF
{
  "schemaVersion": "1.0",
  "artifacts": {
    "covane": {
      "version": "$version",
      "type": "executable",
      "variants": [
$variants_json
      ]
    }
  }
}
EOF

zip_file="$out/$bundle_name.zip"
rm -f "$zip_file"
(cd "$staging" && zip -q -r -X "$zip_file" "$bundle_name")
if command -v shasum > /dev/null; then
    (cd "$out" && shasum -a 256 "$bundle_name.zip" > "$bundle_name.zip.sha256")
else
    (cd "$out" && sha256sum "$bundle_name.zip" > "$bundle_name.zip.sha256")
fi
echo "Wrote $zip_file"
cat "$zip_file.sha256"

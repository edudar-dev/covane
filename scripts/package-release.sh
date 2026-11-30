#!/bin/bash
# Builds the release artifact for one version:
#
#   scripts/package-release.sh 0.1.0 build/release
#
# writes covane-0.1.0.artifactbundle.zip and its .sha256 into the output folder. The
# zip is a SwiftPM artifact bundle (info.json plus the binary), so it can be unpacked
# and run as is, or used later as a binaryTarget, and a Linux variant can join the same
# bundle. The binary is universal: arm64 and x86_64.
set -euo pipefail

usage="usage: package-release.sh <version, such as 0.1.0> <output folder>"
version=${1:?$usage}
out=${2:?$usage}
if ! [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "package-release.sh: $version is not a version like 0.1.0" >&2
    exit 64
fi
root=$(cd "$(dirname "$0")/.." && pwd)
bundle_name="covane-$version.artifactbundle"
variant="covane-$version-macos"

swift build -c release --arch arm64 --arch x86_64 --package-path "$root"
binary="$(swift build -c release --arch arm64 --arch x86_64 --package-path "$root" \
    --show-bin-path)/covane"

mkdir -p "$out"
out=$(cd "$out" && pwd)
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
bundle="$staging/$bundle_name"
mkdir -p "$bundle/$variant/bin"
cp "$binary" "$bundle/$variant/bin/covane"
cp "$root/LICENSE" "$bundle/"
cat > "$bundle/info.json" <<EOF
{
  "schemaVersion": "1.0",
  "artifacts": {
    "covane": {
      "version": "$version",
      "type": "executable",
      "variants": [
        {
          "path": "$variant/bin/covane",
          "supportedTriples": ["arm64-apple-macosx", "x86_64-apple-macosx"]
        }
      ]
    }
  }
}
EOF

zip_file="$out/$bundle_name.zip"
rm -f "$zip_file"
(cd "$staging" && zip -q -r -X "$zip_file" "$bundle_name")
(cd "$out" && shasum -a 256 "$bundle_name.zip" > "$bundle_name.zip.sha256")
echo "Wrote $zip_file"
cat "$zip_file.sha256"

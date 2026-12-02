#!/bin/bash
# Runs every packaging test; CI and the release workflow call this. Needs macOS, with
# python3, node and npm on PATH.
set -euo pipefail

cd "$(dirname "$0")/.."
export PYTHONDONTWRITEBYTECODE=1

while IFS= read -r test; do
    echo "== $test"
    python3 "$test"
done < <(find packaging -name '*_test.py' | sort)

echo "== npm"
node --test packaging/npm/publish_test.mjs

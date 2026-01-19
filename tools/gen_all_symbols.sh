#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPOS_DIR="${SCRIPT_DIR}/../repos"

echo "Generating symbols for all repos..."
echo ""

for repo in "$REPOS_DIR"/*; do
    if [[ -d "$repo" ]]; then
        "$SCRIPT_DIR/gen_symbols_ctags.sh" "$repo" || true
    fi
done

echo ""
echo "Done!"

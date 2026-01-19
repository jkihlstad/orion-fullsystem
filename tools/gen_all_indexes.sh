#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== Generating Repo Indexes ==="
python3 "${SCRIPT_DIR}/gen_repo_indexes.py"

echo ""
echo "=== Generating Symbol Maps ==="
"${SCRIPT_DIR}/gen_all_symbols.sh"

echo ""
echo "=== All indexes generated ==="
echo "Next: run 'rag index --repo all' to update vector store"

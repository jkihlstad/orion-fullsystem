#!/usr/bin/env bash
set -euo pipefail

# Daily refresh script for RAG indexes, symbols, docs, and briefs
# Run this before big coding sessions or on a daily cron

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPOS_DIR="${SCRIPT_DIR}/../repos"
BASE="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "========================================"
echo "ORION ECOSYSTEM DAILY REFRESH"
echo "========================================"
echo ""

# Step 1: Generate repo indexes
echo "== Step 1/5: Generating repo indexes =="
python3 "${SCRIPT_DIR}/gen_repo_indexes.py"
echo ""

# Step 2: Generate symbols (ctags)
echo "== Step 2/5: Generating symbol maps =="
"${SCRIPT_DIR}/gen_all_symbols.sh"
echo ""

# Step 3: Generate ecosystem repo docs
echo "== Step 3/5: Generating repo documentation =="
python3 "${SCRIPT_DIR}/gen_repo_docs.py"
echo ""

# Step 4: Generate repo briefs
echo "== Step 4/5: Generating repo briefs =="
python3 "$BASE/tools/gen_repo_briefs.py"
echo ""

# Step 5: Optional - Re-index RAG if rag CLI exists
if command -v rag &> /dev/null; then
    echo "== Step 5/5: Re-indexing RAG vector store =="
    rag index --repo all
else
    echo "== Step 5/5: Skipping RAG re-index (rag CLI not found) =="
    echo "   To index: rag index --repo all"
fi

echo ""
echo "========================================"
echo "REFRESH COMPLETE"
echo "========================================"
echo ""
echo "Generated artifacts:"
echo "  - repos/*/.rag/repo_index.json"
echo "  - repos/*/.rag/symbols.json"
echo "  - repos/*/.rag/repo_brief.md"
echo "  - repos/ecosystem-docs/REPOS/*.md"
echo ""
echo "Next steps:"
echo "  - Run 'impact <term>' to analyze changes"
echo "  - Use 'claude \"/agentic --all ...\"' for cross-repo work"

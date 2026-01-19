#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Create Handoff File
# Usage: create_handoff.sh <target-repo> <reason>
# Creates a timestamped handoff file in .rag/handoffs/
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ $# -lt 2 ]]; then
    echo "Usage: create_handoff.sh <target-repo> <reason>"
    echo "Example: create_handoff.sh suite-contracts 'Need to add finance.receipt_uploaded eventType'"
    exit 1
fi

TARGET_REPO="$1"
REASON="$2"

# Detect current repo
if gitroot="$(git rev-parse --show-toplevel 2>/dev/null)"; then
    CURRENT_REPO="$(basename "$gitroot")"
    REPO_ROOT="$gitroot"
else
    echo "Error: Not in a git repository" >&2
    exit 1
fi

# Create handoffs directory
HANDOFFS_DIR="${REPO_ROOT}/.rag/handoffs"
mkdir -p "$HANDOFFS_DIR"

# Generate timestamp and filename
TIMESTAMP="$(date -u +%Y-%m-%dT%H%M%SZ)"
FILENAME="${TIMESTAMP}_${TARGET_REPO}.md"
FILEPATH="${HANDOFFS_DIR}/${FILENAME}"

# Create handoff file template
cat > "$FILEPATH" <<EOF
# HANDOFF → ${TARGET_REPO}

**From:** ${CURRENT_REPO}
**Created:** ${TIMESTAMP}
**Reason:** ${REASON}

## Files to Change
- [ ] <!-- file1.ts -->
- [ ] <!-- file2.ts -->

## Patch Summary
<!-- Describe the exact changes needed -->
-

## Tests to Run
\`\`\`bash
# Add test commands here
npm test
\`\`\`

## Notes
<!-- Any additional context -->

---
_To apply: Open ${TARGET_REPO} terminal and run:_
\`\`\`bash
claude "/agentic implement the changes described in ${CURRENT_REPO}/.rag/handoffs/${FILENAME}"
\`\`\`
EOF

echo "Created handoff file: $FILEPATH"
echo ""
echo "Next steps:"
echo "  1. Edit the file to add specific changes"
echo "  2. Open ${TARGET_REPO} terminal"
echo "  3. Run: claude \"/agentic implement changes from ${CURRENT_REPO}/.rag/handoffs/${FILENAME}\""

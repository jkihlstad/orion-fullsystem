#!/bin/bash
#
# Window 81: Refresh all repo docs across the ecosystem.
# Runs gen_repo_docs.py in each repo that has it.
#
# Usage:
#   ./refresh_repo_docs.sh           # Run all repos
#   ./refresh_repo_docs.sh edge      # Run only repos matching "edge"
#

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPOS_DIR="$(dirname "$SCRIPT_DIR")/repos"

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Optional filter
FILTER="${1:-}"

echo -e "${BLUE}=============================================${NC}"
echo -e "${BLUE}  Window 81: Refresh Repo Docs${NC}"
echo -e "${BLUE}=============================================${NC}"
echo ""
echo "  Repos dir: $REPOS_DIR"
echo "  Filter: ${FILTER:-<none>}"
echo ""

# Track stats
TOTAL=0
SUCCESS=0
SKIPPED=0
FAILED=0

# Find all repos with gen_repo_docs.py
for repo_dir in "$REPOS_DIR"/*/; do
    repo_name=$(basename "$repo_dir")

    # Apply filter if provided
    if [[ -n "$FILTER" && ! "$repo_name" =~ $FILTER ]]; then
        continue
    fi

    gen_script="$repo_dir/tools/gen_repo_docs.py"

    TOTAL=$((TOTAL + 1))

    if [[ -f "$gen_script" ]]; then
        echo -e "${BLUE}>>> Processing: ${repo_name}${NC}"

        if python3 "$gen_script" 2>&1; then
            SUCCESS=$((SUCCESS + 1))
            echo -e "${GREEN}    OK${NC}"
        else
            FAILED=$((FAILED + 1))
            echo -e "${RED}    FAILED${NC}"
        fi
        echo ""
    else
        SKIPPED=$((SKIPPED + 1))
        echo -e "${YELLOW}--- Skipping: ${repo_name} (no tools/gen_repo_docs.py)${NC}"
    fi
done

echo -e "${BLUE}=============================================${NC}"
echo -e "${BLUE}  Summary${NC}"
echo -e "${BLUE}=============================================${NC}"
echo ""
echo -e "  Total repos checked: $TOTAL"
echo -e "  ${GREEN}Success: $SUCCESS${NC}"
echo -e "  ${YELLOW}Skipped: $SKIPPED${NC}"
echo -e "  ${RED}Failed: $FAILED${NC}"
echo ""

if [[ $FAILED -gt 0 ]]; then
    exit 1
fi

exit 0

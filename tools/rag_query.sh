#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# rag_query.sh - Simple grep-based RAG query stub
# Window 82: Placeholder for semantic search, using grep-based file matching
# =============================================================================
#
# This is a simple stub that searches docs/index.json files across repos.
# For full semantic search, use the Python-based rag_query.py with embeddings.
#
# Usage:
#   rag_query.sh "search query"
#   rag_query.sh "eventType handler" --limit 20
#
# =============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ORION_ROOT="${SCRIPT_DIR}/.."
REPOS_DIR="${ORION_ROOT}/repos"

# Default settings
LIMIT=10
VERBOSE=0

# Colors
BLUE='\033[0;34m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# =============================================================================
# Parse Arguments
# =============================================================================

usage() {
    echo "Usage: rag_query.sh \"search query\" [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --limit N    Maximum number of results (default: 10)"
    echo "  --verbose    Show more details"
    echo "  --help       Show this help"
    echo ""
    echo "Example:"
    echo "  rag_query.sh \"eventType handler\""
    echo "  rag_query.sh \"API endpoint\" --limit 20"
}

QUERY=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --limit)
            LIMIT="$2"
            shift 2
            ;;
        --verbose)
            VERBOSE=1
            shift
            ;;
        --help)
            usage
            exit 0
            ;;
        -*)
            echo "Unknown option: $1" >&2
            usage
            exit 1
            ;;
        *)
            if [[ -z "$QUERY" ]]; then
                QUERY="$1"
            else
                QUERY="$QUERY $1"
            fi
            shift
            ;;
    esac
done

if [[ -z "$QUERY" ]]; then
    echo "Error: No search query provided" >&2
    usage
    exit 1
fi

# =============================================================================
# Search Functions
# =============================================================================

search_index_files() {
    local query="$1"
    local limit="$2"

    echo -e "${BLUE}=== RAG Query: \"$query\" ===${NC}"
    echo ""

    local count=0
    local results=()

    # Search across all repos for index.json files
    for repo_dir in "${REPOS_DIR}"/*/; do
        if [[ ! -d "$repo_dir" ]]; then
            continue
        fi

        local repo_name
        repo_name=$(basename "$repo_dir")

        # Search in .rag/repo_index.json
        local rag_index="${repo_dir}.rag/repo_index.json"
        if [[ -f "$rag_index" ]]; then
            local matches
            matches=$(grep -in "$query" "$rag_index" 2>/dev/null | head -n 5 || true)
            if [[ -n "$matches" ]]; then
                results+=("${repo_name}/.rag/repo_index.json")
                if [[ $VERBOSE -eq 1 ]]; then
                    echo -e "${GREEN}[$repo_name]${NC} .rag/repo_index.json"
                    echo "$matches" | sed 's/^/    /'
                    echo ""
                fi
            fi
        fi

        # Search in docs/index.json
        local docs_index="${repo_dir}docs/index.json"
        if [[ -f "$docs_index" ]]; then
            local matches
            matches=$(grep -in "$query" "$docs_index" 2>/dev/null | head -n 5 || true)
            if [[ -n "$matches" ]]; then
                results+=("${repo_name}/docs/index.json")
                if [[ $VERBOSE -eq 1 ]]; then
                    echo -e "${GREEN}[$repo_name]${NC} docs/index.json"
                    echo "$matches" | sed 's/^/    /'
                    echo ""
                fi
            fi
        fi

        # Search in .rag/symbols.json
        local symbols="${repo_dir}.rag/symbols.json"
        if [[ -f "$symbols" ]]; then
            local matches
            matches=$(grep -in "$query" "$symbols" 2>/dev/null | head -n 3 || true)
            if [[ -n "$matches" ]]; then
                results+=("${repo_name}/.rag/symbols.json")
            fi
        fi

        ((count++)) || true
    done

    # Print summary
    echo -e "${YELLOW}Found matches in ${#results[@]} index files across $count repos:${NC}"
    echo ""

    local shown=0
    for result in "${results[@]}"; do
        if [[ $shown -ge $limit ]]; then
            echo "  ... and $((${#results[@]} - shown)) more"
            break
        fi
        echo "  - $result"
        ((shown++)) || true
    done
    echo ""
}

search_source_files() {
    local query="$1"
    local limit="$2"

    echo -e "${BLUE}=== Source File Matches ===${NC}"
    echo ""

    # Search common source files
    local source_matches
    source_matches=$(grep -rln --include="*.ts" --include="*.tsx" --include="*.swift" \
        --include="*.js" --include="*.json" --include="*.md" \
        "$query" "${REPOS_DIR}" 2>/dev/null | head -n "$limit" || true)

    if [[ -n "$source_matches" ]]; then
        local count=0
        while IFS= read -r match; do
            # Convert to relative path from repos/
            local rel_path="${match#$REPOS_DIR/}"
            echo "  - $rel_path"
            ((count++)) || true
        done <<< "$source_matches"
        echo ""
        echo -e "${YELLOW}Showing top $count source file matches${NC}"
    else
        echo "  (no source file matches)"
    fi
    echo ""
}

# =============================================================================
# Main
# =============================================================================

main() {
    if [[ ! -d "$REPOS_DIR" ]]; then
        echo "Error: Repos directory not found at $REPOS_DIR" >&2
        exit 1
    fi

    # Search index files first
    search_index_files "$QUERY" "$LIMIT"

    # Then search source files
    search_source_files "$QUERY" "$LIMIT"

    echo -e "${BLUE}=== Query Complete ===${NC}"
    echo ""
    echo "For semantic search with embeddings, use:"
    echo "  python3 ${ORION_ROOT}/rag/tools/rag_query.py \"$QUERY\""
}

main

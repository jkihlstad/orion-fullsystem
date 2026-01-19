#!/usr/bin/env bash
#
# Repo Boundary Guard
#
# Verifies that no files were modified outside the current repository root.
# Use this in CI or pre-commit hooks to prevent accidental cross-repo edits.
#
# Usage:
#   ./tools/guards/guard_repo_boundary.sh [repo_root]
#   ./tools/guards/guard_repo_boundary.sh /path/to/repo
#
set -euo pipefail

REPO_ROOT="${1:-$(pwd)}"

cd "$REPO_ROOT"

# Ensure we're in a git repo
if ! git rev-parse --git-dir > /dev/null 2>&1; then
    echo "ERROR: Not a git repository: $REPO_ROOT"
    exit 1
fi

# Get the actual git root
GIT_ROOT="$(git rev-parse --show-toplevel)"

# Find changed files
CHANGED=$(git status --porcelain 2>/dev/null | awk '{print $2}' || true)

if [[ -z "${CHANGED:-}" ]]; then
    echo "No changes detected."
    exit 0
fi

# Check for any paths that escape the repo (start with ..)
OUTSIDE=""
while IFS= read -r file; do
    if [[ "$file" == ..* ]]; then
        OUTSIDE="$OUTSIDE$file\n"
    fi
done <<< "$CHANGED"

if [[ -n "${OUTSIDE:-}" ]]; then
    echo "Changes detected OUTSIDE repo boundary:"
    echo -e "$OUTSIDE"
    echo ""
    echo "This is not allowed. Each terminal session should only modify"
    echo "files within its designated repository."
    exit 1
fi

# Additional check: ensure all changed files are under GIT_ROOT
VIOLATIONS=""
while IFS= read -r file; do
    FULL_PATH="$GIT_ROOT/$file"
    REAL_PATH=$(realpath "$FULL_PATH" 2>/dev/null || echo "$FULL_PATH")

    if [[ ! "$REAL_PATH" == "$GIT_ROOT"* ]]; then
        VIOLATIONS="$VIOLATIONS$file -> $REAL_PATH\n"
    fi
done <<< "$CHANGED"

if [[ -n "${VIOLATIONS:-}" ]]; then
    echo "Files resolved outside repo root:"
    echo -e "$VIOLATIONS"
    exit 1
fi

echo "Repo boundary OK. All ${#CHANGED[@]} changed files are within: $GIT_ROOT"

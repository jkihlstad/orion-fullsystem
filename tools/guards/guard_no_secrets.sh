#!/usr/bin/env bash
#
# Secrets Guard
#
# Scans staged files for potential secrets before commit.
#
set -euo pipefail

# Patterns that indicate secrets
SECRET_PATTERNS=(
    'sk_live_'
    'sk_test_'
    'sk-or-v1-'
    'CLERK_SECRET_KEY\s*=\s*["\047]sk_'
    'password\s*=\s*["\047][^"\047]{8,}'
    'api_key\s*=\s*["\047][a-zA-Z0-9]{20,}'
    'AWS_SECRET_ACCESS_KEY'
    'PRIVATE.KEY'
)

# Files to check (staged for commit)
STAGED=$(git diff --cached --name-only --diff-filter=ACM 2>/dev/null || true)

if [[ -z "${STAGED:-}" ]]; then
    echo "No staged files to check."
    exit 0
fi

FOUND_SECRETS=""

for file in $STAGED; do
    if [[ ! -f "$file" ]]; then
        continue
    fi

    # Skip binary files
    if file "$file" | grep -q "binary"; then
        continue
    fi

    for pattern in "${SECRET_PATTERNS[@]}"; do
        if grep -qE "$pattern" "$file" 2>/dev/null; then
            MATCHES=$(grep -nE "$pattern" "$file" 2>/dev/null || true)
            FOUND_SECRETS="$FOUND_SECRETS\n$file:\n$MATCHES\n"
        fi
    done
done

if [[ -n "${FOUND_SECRETS:-}" ]]; then
    echo "Potential secrets detected in staged files:"
    echo -e "$FOUND_SECRETS"
    echo ""
    echo "Please remove secrets before committing."
    echo "Use environment variables or .env files (which should be gitignored)."
    exit 1
fi

echo "No secrets detected in staged files."

#!/usr/bin/env bash
#
# Refresh Clerk JWT in golden flow .env file
#
# Usage:
#   ./tools/golden_flow/refresh_jwt.sh [env_file]
#   ./tools/golden_flow/refresh_jwt.sh tools/golden_flow/.env.staging
#
set -euo pipefail

ENV_FILE="${1:-tools/golden_flow/.env}"

if [[ ! -f "$ENV_FILE" ]]; then
    echo "ERROR: Environment file not found: $ENV_FILE"
    echo "  Create it by copying env.example"
    exit 1
fi

# Check required environment variables
if [[ -z "${CLERK_SECRET_KEY:-}" ]]; then
    echo "ERROR: CLERK_SECRET_KEY not set"
    echo "  Set it with: export CLERK_SECRET_KEY='sk_test_...'"
    exit 1
fi

if [[ -z "${CLERK_TEST_USER_ID:-}" ]]; then
    echo "ERROR: CLERK_TEST_USER_ID not set"
    echo "  Set it with: export CLERK_TEST_USER_ID='user_...'"
    exit 1
fi

echo "Minting new JWT token..."
TOKEN="$(python3 tools/clerk/mint_jwt.py)"

if [[ -z "${TOKEN:-}" ]]; then
    echo "ERROR: Failed to mint token"
    exit 1
fi

# Update the env file
# Remove existing CLERK_JWT line and add new one
grep -v '^CLERK_JWT=' "$ENV_FILE" > "$ENV_FILE.tmp" || true
echo "CLERK_JWT=\"$TOKEN\"" >> "$ENV_FILE.tmp"
mv "$ENV_FILE.tmp" "$ENV_FILE"

echo "Refreshed CLERK_JWT in $ENV_FILE"
echo "   Token expires in ~1 hour"

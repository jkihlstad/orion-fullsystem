#!/usr/bin/env python3
"""
Clerk JWT Minting Tool

Mints a session token for a test user without needing to copy/paste from iOS apps.

Required environment variables:
  CLERK_SECRET_KEY    - Your Clerk secret key (sk_test_... or sk_live_...)
  CLERK_TEST_USER_ID  - A Clerk user ID to mint tokens for (user_...)
  CLERK_API_BASE      - Clerk API base URL (default: https://api.clerk.com/v1)

Usage:
  export CLERK_SECRET_KEY="sk_test_..."
  export CLERK_TEST_USER_ID="user_..."
  python3 tools/clerk/mint_jwt.py

The script prints the JWT token to stdout for easy piping.
"""
import json
import os
import sys
import urllib.request
import urllib.error

CLERK_SECRET_KEY = os.getenv("CLERK_SECRET_KEY", "")
CLERK_API_BASE = os.getenv("CLERK_API_BASE", "https://api.clerk.com/v1")
CLERK_TEST_USER_ID = os.getenv("CLERK_TEST_USER_ID", "")

def api_request(method: str, path: str, body: dict = None):
    """Make an authenticated request to Clerk API."""
    url = CLERK_API_BASE.rstrip("/") + path
    headers = {
        "Authorization": f"Bearer {CLERK_SECRET_KEY}",
        "Content-Type": "application/json",
        "Accept": "application/json",
    }

    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")

    req = urllib.request.Request(url, method=method, headers=headers, data=data)

    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            return resp.status, json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        error_body = e.read().decode("utf-8", errors="ignore")
        return e.code, {"error": error_body}

def main():
    # Validate required environment variables
    if not CLERK_SECRET_KEY:
        print("ERROR: Missing CLERK_SECRET_KEY environment variable", file=sys.stderr)
        print("  Set it with: export CLERK_SECRET_KEY='sk_test_...'", file=sys.stderr)
        sys.exit(1)

    if not CLERK_TEST_USER_ID:
        print("ERROR: Missing CLERK_TEST_USER_ID environment variable", file=sys.stderr)
        print("  Set it with: export CLERK_TEST_USER_ID='user_...'", file=sys.stderr)
        sys.exit(1)

    # Try to create a session token for the user
    # Clerk's API endpoint for creating tokens varies by plan/version
    # Common patterns:
    #   POST /users/{user_id}/tokens
    #   POST /sessions (with user_id in body)

    # Try the tokens endpoint first
    status, data = api_request(
        "POST",
        f"/users/{CLERK_TEST_USER_ID}/tokens",
        body={"expires_in_seconds": 3600}
    )

    if status == 404:
        # Fallback: try creating a sign-in token
        status, data = api_request(
            "POST",
            "/sign_in_tokens",
            body={"user_id": CLERK_TEST_USER_ID}
        )

    if status >= 400:
        print(f"ERROR: Clerk API returned {status}", file=sys.stderr)
        print(f"  Response: {data}", file=sys.stderr)
        sys.exit(2)

    # Extract token from response (field name varies)
    token = (
        data.get("token") or
        data.get("jwt") or
        data.get("session_token") or
        data.get("object", {}).get("token") if isinstance(data.get("object"), dict) else None
    )

    if not token:
        print("ERROR: Could not find token in response", file=sys.stderr)
        print(f"  Response keys: {list(data.keys())}", file=sys.stderr)
        print(f"  Full response: {json.dumps(data, indent=2)}", file=sys.stderr)
        sys.exit(3)

    # Print token to stdout (for piping)
    print(token)

if __name__ == "__main__":
    main()

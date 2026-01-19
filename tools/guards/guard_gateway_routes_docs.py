#!/usr/bin/env python3
"""
Guard: Gateway Routes Documentation Check

Window 83 - Repo-local guard script
Ensures all /v1/* API routes in the edge-gateway-worker are documented.
Extracts routes from TypeScript source files and compares against the
routes manifest file.

Usage:
    python3 guard_gateway_routes_docs.py --repo /path/to/edge-gateway-worker
    python3 guard_gateway_routes_docs.py --repo /path/to/edge-gateway-worker --manifest docs/_routes.json

Exit codes:
    0 - All routes are documented
    1 - Some routes are missing from documentation
"""
import argparse
import json
import re
import sys
from pathlib import Path


# Directories to skip when scanning for routes
SKIP_DIRS = {
    "node_modules",
    "dist",
    "build",
    ".git",
    ".wrangler",
    "coverage",
    ".turbo",
    "__tests__",
    "test",
    "tests",
    "fixtures",
    "__mocks__"
}

# Pattern to match route strings like "/v1/events/ingest"
ROUTE_PATTERN = re.compile(r'''["'](/v1/[a-zA-Z0-9_\-\/]+)["']''')


def should_skip(path: Path) -> bool:
    """Check if path should be skipped based on directory parts."""
    for part in path.parts:
        if part in SKIP_DIRS:
            return True
    return False


def extract_routes_from_file(file_path: Path) -> set[str]:
    """Extract all /v1/* route paths from a TypeScript file."""
    routes = set()
    try:
        content = file_path.read_text(errors="ignore")
        for match in ROUTE_PATTERN.finditer(content):
            route = match.group(1)
            # Normalize: remove trailing slashes
            route = route.rstrip("/")
            routes.add(route)
    except IOError:
        pass
    return routes


def scan_repo_for_routes(repo_path: Path) -> set[str]:
    """Scan all TypeScript files in repo for route definitions."""
    all_routes = set()

    for ts_file in repo_path.rglob("*.ts"):
        if should_skip(ts_file):
            continue
        routes = extract_routes_from_file(ts_file)
        all_routes.update(routes)

    # Also check .tsx files
    for tsx_file in repo_path.rglob("*.tsx"):
        if should_skip(tsx_file):
            continue
        routes = extract_routes_from_file(tsx_file)
        all_routes.update(routes)

    return all_routes


def load_documented_routes(manifest_path: Path) -> set[str]:
    """Load documented routes from the manifest JSON file."""
    if not manifest_path.exists():
        return set()

    try:
        data = json.loads(manifest_path.read_text())

        # Support multiple manifest formats
        routes = set()

        # Format 1: {"routes": ["/v1/...", ...]}
        if "routes" in data:
            for route in data["routes"]:
                if isinstance(route, str):
                    routes.add(route.rstrip("/"))
                elif isinstance(route, dict) and "path" in route:
                    routes.add(route["path"].rstrip("/"))

        # Format 2: {"endpoints": [...]}
        if "endpoints" in data:
            for endpoint in data["endpoints"]:
                if isinstance(endpoint, str):
                    routes.add(endpoint.rstrip("/"))
                elif isinstance(endpoint, dict) and "path" in endpoint:
                    routes.add(endpoint["path"].rstrip("/"))

        # Format 3: {"paths": {"/v1/...": {...}, ...}}  (OpenAPI-like)
        if "paths" in data:
            for path in data["paths"].keys():
                routes.add(path.rstrip("/"))

        return routes
    except (json.JSONDecodeError, IOError) as e:
        print(f"[WARN] Failed to parse manifest: {e}", file=sys.stderr)
        return set()


def main():
    parser = argparse.ArgumentParser(
        description="Guard that gateway routes are documented"
    )
    parser.add_argument(
        "--repo",
        required=True,
        help="Path to the edge-gateway-worker repository"
    )
    parser.add_argument(
        "--manifest",
        default="docs/_routes.json",
        help="Relative path to routes manifest (default: docs/_routes.json)"
    )
    parser.add_argument(
        "--verbose", "-v",
        action="store_true",
        help="Show all found routes"
    )
    parser.add_argument(
        "--create-manifest",
        action="store_true",
        help="Create/update the manifest with found routes"
    )
    args = parser.parse_args()

    repo_path = Path(args.repo).resolve()
    manifest_path = repo_path / args.manifest

    if not repo_path.exists():
        print(f"[ERROR] Repository path does not exist: {repo_path}", file=sys.stderr)
        sys.exit(1)

    print(f"[guard] Scanning repo: {repo_path}")
    print(f"[guard] Manifest: {manifest_path}")

    # Find all routes in code
    code_routes = scan_repo_for_routes(repo_path)
    print(f"[guard] Found {len(code_routes)} routes in code")

    if args.verbose:
        print("\n[guard] Routes found in code:")
        for route in sorted(code_routes):
            print(f"  - {route}")

    # Load documented routes
    documented_routes = load_documented_routes(manifest_path)
    print(f"[guard] Found {len(documented_routes)} routes in manifest")

    if args.verbose and documented_routes:
        print("\n[guard] Routes in manifest:")
        for route in sorted(documented_routes):
            print(f"  - {route}")

    # Find missing routes
    missing = code_routes - documented_routes

    # Create/update manifest if requested
    if args.create_manifest:
        manifest_path.parent.mkdir(parents=True, exist_ok=True)
        manifest_data = {
            "routes": sorted(code_routes),
            "_comment": "Auto-generated by guard_gateway_routes_docs.py"
        }
        manifest_path.write_text(json.dumps(manifest_data, indent=2) + "\n")
        print(f"\n[guard] Created/updated manifest: {manifest_path}")
        sys.exit(0)

    if not manifest_path.exists():
        print(f"\n[FAIL] Routes manifest not found: {manifest_path}", file=sys.stderr)
        print("\n[FIX] Create the manifest file:", file=sys.stderr)
        print(f"  python3 {__file__} --repo {repo_path} --create-manifest", file=sys.stderr)
        sys.exit(1)

    if missing:
        print(f"\n[FAIL] {len(missing)} route(s) are not documented:", file=sys.stderr)
        for route in sorted(missing):
            print(f"  [MISSING] {route}", file=sys.stderr)

        print(f"\n[FIX] Add these routes to {args.manifest}:", file=sys.stderr)
        print(json.dumps({"routes": sorted(missing)}, indent=2), file=sys.stderr)

        print("\nOr regenerate the manifest:", file=sys.stderr)
        print(f"  python3 {__file__} --repo {repo_path} --create-manifest", file=sys.stderr)
        sys.exit(1)
    else:
        # Also check for routes documented but no longer in code (stale docs)
        stale = documented_routes - code_routes
        if stale:
            print(f"\n[WARN] {len(stale)} documented route(s) not found in code (may be stale):")
            for route in sorted(stale):
                print(f"  [STALE?] {route}")

        print(f"\n[PASS] All {len(code_routes)} routes are documented")
        sys.exit(0)


if __name__ == "__main__":
    main()

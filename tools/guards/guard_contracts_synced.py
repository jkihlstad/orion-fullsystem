#!/usr/bin/env python3
"""
Guard: Contract Files Sync Verification

Window 83/84 - Repo-local guard script with standardized iOS path
Window 87 - Added EventCatalog.json sync verification

Compares SHA256 hash of generated contract files between suite-contracts
and iOS repositories to ensure they stay in sync.

Usage:
    # Using default standardized path (ios/Shared/Generated/EventTypes.swift)
    python3 guard_contracts_synced.py \\
        --suite /path/to/suite-contracts \\
        --ios /path/to/ios-repo

    # Override with custom path if needed
    python3 guard_contracts_synced.py \\
        --suite /path/to/suite-contracts \\
        --ios /path/to/ios-repo \\
        --relative custom/path/EventTypes.swift

    # Window 87: Check EventCatalog.json sync
    python3 guard_contracts_synced.py \\
        --suite /path/to/suite-contracts \\
        --ios /path/to/ios-repo \\
        --check-catalog

Exit codes:
    0 - Files are in sync (hashes match)
    1 - Files are out of sync (hash mismatch) or file missing
"""
import argparse
import hashlib
import sys
from pathlib import Path


# Standard iOS path convention (Window 84)
# All iOS repos use this path: ios-<app>/ios/Shared/Generated/EventTypes.swift
DEFAULT_IOS_RELATIVE_PATH = "ios/Shared/Generated/EventTypes.swift"

# Window 87: EventCatalog.json paths
DEFAULT_CATALOG_SOURCE = "Generated/EventCatalog.json"
DEFAULT_CATALOG_RELATIVE = "ios/Shared/Generated/EventCatalog.json"


def compute_sha256(file_path: Path) -> str | None:
    """Compute SHA256 hash of a file. Returns None if file doesn't exist."""
    if not file_path.exists():
        return None

    sha256 = hashlib.sha256()
    try:
        with open(file_path, "rb") as f:
            for chunk in iter(lambda: f.read(8192), b""):
                sha256.update(chunk)
        return sha256.hexdigest()
    except IOError as e:
        print(f"[ERROR] Failed to read file: {e}", file=sys.stderr)
        return None


def main():
    parser = argparse.ArgumentParser(
        description="Guard that contract files are synced between repos"
    )
    parser.add_argument(
        "--suite",
        required=True,
        help="Path to suite-contracts repository"
    )
    parser.add_argument(
        "--ios",
        required=True,
        help="Path to iOS repository"
    )
    parser.add_argument(
        "--relative",
        default=DEFAULT_IOS_RELATIVE_PATH,
        help=f"Relative path to EventTypes.swift inside iOS repo (default: {DEFAULT_IOS_RELATIVE_PATH})"
    )
    parser.add_argument(
        "--source-file",
        default="Generated/EventTypes.swift",
        help="Source file path relative to suite-contracts (default: Generated/EventTypes.swift)"
    )
    parser.add_argument(
        "--verbose", "-v",
        action="store_true",
        help="Show hash values"
    )
    parser.add_argument(
        "--check-catalog",
        action="store_true",
        help="Window 87: Also check EventCatalog.json sync"
    )
    parser.add_argument(
        "--catalog-relative",
        default=DEFAULT_CATALOG_RELATIVE,
        help=f"Relative path to EventCatalog.json in iOS repo (default: {DEFAULT_CATALOG_RELATIVE})"
    )
    args = parser.parse_args()

    suite_path = Path(args.suite).resolve()
    ios_path = Path(args.ios).resolve()

    # Build full file paths
    source_file = suite_path / args.source_file
    target_file = ios_path / args.relative

    print(f"[guard] Checking contract sync:")
    print(f"  Source: {source_file}")
    print(f"  Target: {target_file}")

    # Validate paths exist
    if not suite_path.exists():
        print(f"[ERROR] suite-contracts path does not exist: {suite_path}", file=sys.stderr)
        sys.exit(1)

    if not ios_path.exists():
        print(f"[ERROR] iOS repo path does not exist: {ios_path}", file=sys.stderr)
        sys.exit(1)

    # Compute hashes
    source_hash = compute_sha256(source_file)
    target_hash = compute_sha256(target_file)

    if source_hash is None:
        print(f"\n[FAIL] Source file not found: {source_file}", file=sys.stderr)
        print("\n[FIX] Regenerate contracts:", file=sys.stderr)
        print(f"  cd {suite_path}", file=sys.stderr)
        print("  ./scripts/generate.sh  # or npm run generate", file=sys.stderr)
        sys.exit(1)

    if target_hash is None:
        print(f"\n[FAIL] Target file not found: {target_file}", file=sys.stderr)
        print("\n[FIX] Copy the generated file to the iOS repo:", file=sys.stderr)
        print(f"  cp {source_file} {target_file}", file=sys.stderr)
        print("\nOr run the sync script if available:", file=sys.stderr)
        print("  ./scripts/sync_contracts.sh", file=sys.stderr)
        sys.exit(1)

    if args.verbose:
        print(f"\n  Source hash: {source_hash}")
        print(f"  Target hash: {target_hash}")

    if source_hash == target_hash:
        print(f"\n[PASS] Files are in sync (SHA256: {source_hash[:16]}...)")
    else:
        print(f"\n[FAIL] Files are OUT OF SYNC!", file=sys.stderr)
        print(f"  Source hash: {source_hash[:16]}...", file=sys.stderr)
        print(f"  Target hash: {target_hash[:16]}...", file=sys.stderr)
        print("\n[FIX] Update the iOS repo with the latest generated file:", file=sys.stderr)
        print(f"  cp {source_file} {target_file}", file=sys.stderr)
        print("\nThen commit the change in the iOS repo:", file=sys.stderr)
        print(f"  cd {ios_path}", file=sys.stderr)
        print(f"  git add {args.relative}", file=sys.stderr)
        print("  git commit -m 'Sync EventTypes.swift from suite-contracts'", file=sys.stderr)
        print("\nAlternatively, run the full sync workflow:", file=sys.stderr)
        print("  ./tools/release_check.sh", file=sys.stderr)
        sys.exit(1)

    # Window 87: Check EventCatalog.json sync if requested
    if args.check_catalog:
        print("\n[guard] Checking EventCatalog.json sync (Window 87):")

        catalog_source = suite_path / DEFAULT_CATALOG_SOURCE
        catalog_target = ios_path / args.catalog_relative

        print(f"  Source: {catalog_source}")
        print(f"  Target: {catalog_target}")

        catalog_source_hash = compute_sha256(catalog_source)
        catalog_target_hash = compute_sha256(catalog_target)

        if catalog_source_hash is None:
            print(f"\n[FAIL] EventCatalog.json source not found: {catalog_source}", file=sys.stderr)
            print("\n[FIX] Generate EventCatalog.json:", file=sys.stderr)
            print(f"  cd {suite_path}", file=sys.stderr)
            print("  python3 tools/gen_event_catalog.py", file=sys.stderr)
            sys.exit(1)

        if catalog_target_hash is None:
            print(f"\n[FAIL] EventCatalog.json target not found: {catalog_target}", file=sys.stderr)
            print("\n[FIX] Copy the generated file to the iOS repo:", file=sys.stderr)
            print(f"  cp {catalog_source} {catalog_target}", file=sys.stderr)
            sys.exit(1)

        if args.verbose:
            print(f"\n  Source hash: {catalog_source_hash}")
            print(f"  Target hash: {catalog_target_hash}")

        if catalog_source_hash == catalog_target_hash:
            print(f"\n[PASS] EventCatalog.json in sync (SHA256: {catalog_source_hash[:16]}...)")
        else:
            print(f"\n[FAIL] EventCatalog.json OUT OF SYNC!", file=sys.stderr)
            print(f"  Source hash: {catalog_source_hash[:16]}...", file=sys.stderr)
            print(f"  Target hash: {catalog_target_hash[:16]}...", file=sys.stderr)
            print("\n[FIX] Update the iOS repo with the latest EventCatalog.json:", file=sys.stderr)
            print(f"  cp {catalog_source} {catalog_target}", file=sys.stderr)
            sys.exit(1)

    sys.exit(0)


if __name__ == "__main__":
    main()

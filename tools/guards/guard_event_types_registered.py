#!/usr/bin/env python3
"""
Guard: Event Types Registry Check

Window 83 - Repo-local guard script (bonus guard)
Scans TypeScript and Swift files for event type strings and ensures
each found event type exists in the suite-contracts registry.json.

Usage:
    python3 guard_event_types_registered.py --repo /path/to/repo --contracts /path/to/suite-contracts
    python3 guard_event_types_registered.py --repo /path/to/ios-finance --contracts /path/to/suite-contracts

Exit codes:
    0 - All event types are registered
    1 - Unknown event types found
"""
import argparse
import json
import re
import sys
from pathlib import Path


# Directories to skip
SKIP_DIRS = {
    ".git",
    "node_modules",
    "DerivedData",
    "dist",
    "build",
    ".swiftpm",
    ".build",
    "__pycache__",
    "Pods",
    "Carthage",
    ".next",
    "coverage",
    ".turbo",
    ".wrangler",
    "Generated",
    "_generated"
}

# File extensions to scan
SCAN_EXTENSIONS = {".ts", ".tsx", ".swift", ".js", ".jsx"}

# Known false positives that match the event type pattern
FALSE_POSITIVES = {
    # SF Symbols and UI patterns
    "calendar.circle", "calendar.badge", "calendar.day",
    "star.fill", "checkmark.circle", "xmark.circle",
    # Consent scope values (not event types)
    "email.content", "audio.capture", "ai.analysis",
    "location.precise", "contacts.read", "photos.access",
    # Test/example patterns
    "test.event", "example.event", "mock.event",
    # Common false matches
    "import.meta", "console.log", "console.error",
    "object.keys", "array.from", "promise.all",
}


def load_registry(contracts_path: Path) -> tuple[set[str], set[str]]:
    """Load known event types and derive valid domains from registry.json."""
    registry_path = contracts_path / "registry" / "registry.json"

    if not registry_path.exists():
        print(f"[WARN] Registry not found: {registry_path}")
        return set(), set()

    try:
        data = json.loads(registry_path.read_text())
        known = set(data.get("eventTypes", {}).keys())

        # Derive domains from known event types
        domains = sorted({e.split(".", 1)[0] for e in known if "." in e})

        return known, domains
    except (json.JSONDecodeError, IOError) as e:
        print(f"[WARN] Failed to parse registry: {e}")
        return set(), set()


def build_event_regex(domains: list[str]) -> re.Pattern:
    """Build regex that matches event type patterns with known domains."""
    if not domains:
        # Fallback: match any domain.action pattern
        return re.compile(r'["\']([a-z][a-z0-9_]*)\.([a-z][a-z0-9_]*)["\']', re.IGNORECASE)

    # Build alternation for known domains
    domain_alt = "|".join(re.escape(d) for d in domains)
    return re.compile(r'["\'](' + domain_alt + r')\.([a-z][a-z0-9_]*)["\']', re.IGNORECASE)


def should_skip(path: Path) -> bool:
    """Check if path should be skipped."""
    for part in path.parts:
        if part in SKIP_DIRS:
            return True
    return False


def scan_file(file_path: Path, event_regex: re.Pattern) -> set[str]:
    """Scan a file for event type patterns."""
    events = set()
    try:
        content = file_path.read_text(errors="ignore")
        for match in event_regex.finditer(content):
            event_type = f"{match.group(1)}.{match.group(2)}"
            events.add(event_type.lower())  # Normalize to lowercase
    except IOError:
        pass
    return events


def scan_repo(repo_path: Path, event_regex: re.Pattern) -> dict[str, list[str]]:
    """Scan repository for event types, returns {event_type: [file_paths]}."""
    events_map = {}

    for ext in SCAN_EXTENSIONS:
        for file_path in repo_path.rglob(f"*{ext}"):
            if should_skip(file_path):
                continue

            events = scan_file(file_path, event_regex)
            for event in events:
                if event not in events_map:
                    events_map[event] = []
                events_map[event].append(str(file_path.relative_to(repo_path)))

    return events_map


def main():
    parser = argparse.ArgumentParser(
        description="Guard that event types are registered"
    )
    parser.add_argument(
        "--repo",
        required=True,
        help="Path to the repository to scan"
    )
    parser.add_argument(
        "--contracts",
        required=True,
        help="Path to suite-contracts repository"
    )
    parser.add_argument(
        "--verbose", "-v",
        action="store_true",
        help="Show all found event types"
    )
    parser.add_argument(
        "--warn-only",
        action="store_true",
        help="Exit 0 even if unknown event types found (just warn)"
    )
    args = parser.parse_args()

    repo_path = Path(args.repo).resolve()
    contracts_path = Path(args.contracts).resolve()

    if not repo_path.exists():
        print(f"[ERROR] Repository path does not exist: {repo_path}", file=sys.stderr)
        sys.exit(1)

    if not contracts_path.exists():
        print(f"[ERROR] Contracts path does not exist: {contracts_path}", file=sys.stderr)
        sys.exit(1)

    print(f"[guard] Scanning repo: {repo_path}")
    print(f"[guard] Registry: {contracts_path}/registry/registry.json")

    # Load registry
    known_events, domains = load_registry(contracts_path)
    print(f"[guard] Known event types: {len(known_events)}")
    print(f"[guard] Valid domains: {', '.join(domains) if domains else '(none)'}")

    # Build regex from domains
    event_regex = build_event_regex(domains)

    # Scan repo
    events_map = scan_repo(repo_path, event_regex)
    print(f"[guard] Found {len(events_map)} event types in code")

    if args.verbose:
        print("\n[guard] Event types found:")
        for event in sorted(events_map.keys()):
            print(f"  - {event}")

    # Normalize known events for case-insensitive comparison
    known_lower = {e.lower() for e in known_events}

    # Find unknown event types
    unknown = {}
    for event, files in events_map.items():
        if event.lower() not in known_lower and event.lower() not in FALSE_POSITIVES:
            unknown[event] = files

    if unknown:
        print(f"\n[FAIL] {len(unknown)} unknown event type(s) found:", file=sys.stderr)

        for event in sorted(unknown.keys())[:20]:
            files = unknown[event][:3]
            print(f"  [UNKNOWN] {event}", file=sys.stderr)
            for f in files:
                print(f"            in: {f}", file=sys.stderr)

        if len(unknown) > 20:
            print(f"  ... and {len(unknown) - 20} more", file=sys.stderr)

        print("\n[FIX] Add these event types to suite-contracts/registry/registry.json:", file=sys.stderr)
        print(f"  cd {contracts_path}", file=sys.stderr)
        print("  Edit registry/registry.json and add entries for:", file=sys.stderr)
        for event in sorted(unknown.keys())[:10]:
            print(f"    \"{event}\": {{ \"description\": \"...\" }}", file=sys.stderr)

        print("\nOr update the false positives in this script if these are not real event types.", file=sys.stderr)

        if args.warn_only:
            print("\n[guard] (warn-only mode: continuing anyway)")
            sys.exit(0)
        else:
            sys.exit(1)
    else:
        print(f"\n[PASS] All {len(events_map)} event types are registered")
        sys.exit(0)


if __name__ == "__main__":
    main()

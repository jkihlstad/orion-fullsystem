#!/usr/bin/env python3
"""
Global eventType scanner for release checks.
Scans all code files across repos and checks against registry.json.
Derives valid domains from registry to avoid false positives.
"""
import json
import re
import sys
from pathlib import Path

BASE = Path("/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos")
REGISTRY = BASE / "suite-contracts" / "registry" / "registry.json"

# Directories to skip (including tests, vendor, generated)
SKIP_DIR_PARTS = {
    ".git", "node_modules", "DerivedData", "dist", "build",
    ".swiftpm", ".build", ".rag", "__pycache__",
    "Pods", "Carthage", ".next", "coverage", ".turbo",
    "Vendor", "vendors", "Generated", "_generated",
    "Tests", "test", "__tests__", "Fixtures", "fixtures",
    "Mocks", "mocks", "Stubs", "stubs"
}

# File extensions to scan (code files where eventTypes appear)
SCAN_EXTENSIONS = {".ts", ".tsx", ".js", ".jsx", ".swift"}

# Known false positives (SF Symbols, consent scopes, examples, test patterns)
FALSE_POSITIVE_PATTERNS = {
    # SF Symbol icon names that match domain.suffix pattern
    "calendar.circle", "calendar.badge", "calendar.day",
    # Consent scope values (not eventTypes)
    "email.content", "audio.capture", "ai.analysis",
    # Test/example patterns
    "finance.test_event", "finance.xxx",
}


def load_registry():
    """Load known eventTypes and derive valid domains from registry.json"""
    if not REGISTRY.exists():
        print(f"[WARN] Registry not found: {REGISTRY}")
        return set(), set()

    try:
        data = json.loads(REGISTRY.read_text())
        known = set(data.get("eventTypes", {}).keys())
        # Derive domains from known eventTypes
        domains = sorted({e.split(".", 1)[0] for e in known if "." in e})
        return known, domains
    except Exception as e:
        print(f"[WARN] Failed to parse registry: {e}")
        return set(), set()


def build_event_re(domains):
    """Build regex that only matches known domain prefixes"""
    if not domains:
        # Fallback if no domains found
        return re.compile(r'["\']([a-z]+)\.([a-z0-9_]+)["\']')

    # Escape domain names and build alternation
    dom_alt = "|".join(re.escape(d) for d in domains)
    return re.compile(r'["\'](' + dom_alt + r')\.([a-z0-9_]+)["\']')


def should_skip(path: Path) -> bool:
    """Check if path should be skipped"""
    for part in path.parts:
        if part in SKIP_DIR_PARTS:
            return True
    return False


def scan_file(path: Path, event_re) -> set:
    """Scan a file for eventType patterns"""
    try:
        content = path.read_text(errors="ignore")
        matches = set()
        for m in event_re.finditer(content):
            event_type = f"{m.group(1)}.{m.group(2)}"
            matches.add(event_type)
        return matches
    except Exception:
        return set()


def scan_repos(event_re):
    """Scan all repos for eventTypes"""
    all_events = {}  # eventType -> list of files

    for repo_dir in BASE.iterdir():
        if not repo_dir.is_dir():
            continue
        if repo_dir.name.startswith("."):
            continue

        for path in repo_dir.rglob("*"):
            if not path.is_file():
                continue
            if path.suffix not in SCAN_EXTENSIONS:
                continue
            if should_skip(path):
                continue

            events = scan_file(path, event_re)
            for event in events:
                if event not in all_events:
                    all_events[event] = []
                all_events[event].append(str(path.relative_to(BASE)))

    return all_events


def main(warn_only=False):
    print("[scan] Loading registry...")
    known, domains = load_registry()
    print(f"[scan] Known eventTypes: {len(known)}")
    print(f"[scan] Valid domains: {', '.join(domains) if domains else '(none)'}")

    # Build regex from domains
    event_re = build_event_re(domains)

    print("[scan] Scanning repos for eventTypes...")
    found = scan_repos(event_re)
    print(f"[scan] Found eventTypes in code: {len(found)}")

    # Filter for unknown eventTypes (excluding known false positives)
    unknown = {}
    for event, files in found.items():
        if event not in known and event not in FALSE_POSITIVE_PATTERNS:
            unknown[event] = files

    if unknown:
        print(f"\n[scan] Unknown eventTypes detected ({len(unknown)}):")
        for event in sorted(unknown.keys())[:30]:
            files = unknown[event][:3]  # Show first 3 files
            print(f"  - {event}")
            for f in files:
                print(f"      in: {f}")

        if len(unknown) > 30:
            print(f"  ... and {len(unknown) - 30} more")

        print("\n[scan] These eventTypes are not in suite-contracts/registry/registry.json")
        print("[scan] Add them to the registry or fix the references before release.")

        if warn_only:
            print("[scan] (warn-only mode: continuing anyway)")
            sys.exit(0)
        else:
            sys.exit(1)
    else:
        print("\n[scan] All eventTypes are registered ✅")
        sys.exit(0)


if __name__ == "__main__":
    import argparse
    parser = argparse.ArgumentParser(description="Scan repos for unknown eventTypes")
    parser.add_argument("--warn-only", action="store_true",
                        help="Exit 0 even if unknown eventTypes found (just warn)")
    args = parser.parse_args()

    main(warn_only=args.warn_only)

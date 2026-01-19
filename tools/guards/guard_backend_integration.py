#!/usr/bin/env python3
"""
Backend Integration Guard

Verifies that all ios-* repos use OrionSuiteKit for backend integration.
Prevents custom/divergent gateway implementations.

Windows 126-127: Enhanced checks for OrionGatewayClient and JWT token provider.

Usage:
    python3 guard_backend_integration.py [--warn-only]

Options:
    --warn-only    Report violations as warnings instead of errors (for gradual migration)
"""
import sys
import re
import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REPOS = ROOT / "repos"

# Forbidden patterns (direct backend calls bypassing gateway)
FORBIDDEN_PATTERNS = [
    ("Direct Convex call", r"convex\.(client|mutation|query)"),
    ("Direct Neo4j call", r"neo4j\.driver|NEO4J_URI"),
    ("Custom event envelope", r"struct\s+\w*Event\w*:\s*Codable(?!.*OrionEventEnvelope)"),
    ("Raw URLSession to gateway", r"URLSession\.shared\.data.*gateway"),
    ("Hardcoded JWT", r'Bearer\s+[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+'),
]

# Required patterns for backend integration (Windows 126-127 stricter requirements)
REQUIRED_BACKEND = [
    ("OrionSuiteKit import", r"import\s+OrionSuiteKit"),
    ("OrionBackend usage", r"OrionBackend\s*\("),
    ("OrionEventEmitter usage", r"OrionEventEmitter|\.emitEvent\(|runtime\.events"),
    ("OrionGatewayClient usage", r"OrionGatewayClient|OrionBackend.*gatewayURL|\.gateway\."),
    ("JWT token provider setup", r"getJWT\s*:|ClerkTokenProvider|TokenProvider|async\s+throws\s*->\s*String"),
]

# Recommended patterns (warn if missing, but don't fail)
RECOMMENDED_PATTERNS = [
    ("ClerkTokenProvider", r"ClerkTokenProvider"),
    ("Consent version", r"consentVersion"),
    ("Error handling", r"OrionError|OrionNetworkError"),
]

SKIP_DIRS = {"DerivedData", ".build", ".swiftpm", "Pods", ".git", "build"}

def should_skip(path: Path) -> bool:
    return any(part in SKIP_DIRS for part in path.parts)

def scan_swift_files(repo: Path) -> str:
    content = []
    for f in repo.rglob("*.swift"):
        if should_skip(f):
            continue
        try:
            content.append(f.read_text(errors="ignore"))
        except Exception:
            pass
    return "\n".join(content)

def check_forbidden(text: str, repo_name: str) -> list:
    errors = []
    for name, pattern in FORBIDDEN_PATTERNS:
        if re.search(pattern, text, re.IGNORECASE):
            errors.append(f"{repo_name}: FORBIDDEN - '{name}' detected (use OrionSuiteKit gateway)")
    return errors

def check_required(text: str, repo_name: str) -> list:
    errors = []
    for name, pattern in REQUIRED_BACKEND:
        if not re.search(pattern, text):
            errors.append(f"{repo_name}: missing required '{name}'")
    return errors

def check_recommended(text: str, repo_name: str) -> list:
    warnings = []
    for name, pattern in RECOMMENDED_PATTERNS:
        if not re.search(pattern, text):
            warnings.append(f"{repo_name}: recommended pattern missing '{name}'")
    return warnings

def main():
    parser = argparse.ArgumentParser(
        description="Backend Integration Guard - Verifies OrionSuiteKit backend patterns"
    )
    parser.add_argument(
        "--warn-only",
        action="store_true",
        help="Report violations as warnings instead of errors (for gradual migration)"
    )
    args = parser.parse_args()

    if not REPOS.exists():
        print(f"ERROR: REPOS not found: {REPOS}")
        sys.exit(1)

    ios_repos = [r for r in REPOS.iterdir() if r.is_dir() and r.name.startswith("ios-")]

    if not ios_repos:
        print("[guard_backend_integration] No ios-* repos found.")
        sys.exit(0)

    print(f"[guard_backend_integration] Scanning {len(ios_repos)} iOS repos...")
    if args.warn_only:
        print("[guard_backend_integration] Running in --warn-only mode (errors treated as warnings)")

    all_errors = []
    all_warnings = []

    for repo in sorted(ios_repos):
        swift_files = list(repo.rglob("*.swift"))[:1]
        if not swift_files:
            continue

        text = scan_swift_files(repo)
        all_errors.extend(check_forbidden(text, repo.name))
        all_errors.extend(check_required(text, repo.name))
        all_warnings.extend(check_recommended(text, repo.name))

    # In warn-only mode, convert errors to warnings
    if args.warn_only:
        all_warnings = all_errors + all_warnings
        all_errors = []

    # Print warnings
    if all_warnings:
        print("\nWarnings:")
        for w in all_warnings:
            print(f"  [WARN] {w}")

    if all_errors:
        print("\n[FAIL] Backend Integration Guard FAILED:\n")
        for e in all_errors:
            print(f"  [ERROR] {e}")
        print(f"\nTotal: {len(all_errors)} errors, {len(all_warnings)} warnings")
        print("\nRequired backend patterns (Windows 126-127):")
        for name, pattern in REQUIRED_BACKEND:
            print(f"  - {name}: {pattern}")
        sys.exit(1)

    print(f"\n[PASS] Backend Integration Guard PASSED ({len(ios_repos)} repos, {len(all_warnings)} warnings)")
    sys.exit(0)

if __name__ == "__main__":
    main()

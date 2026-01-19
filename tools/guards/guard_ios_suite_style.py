#!/usr/bin/env python3
"""
iOS Suite Style Guard

Verifies that all ios-* repos follow the OrionSuiteKit patterns.
Fails CI if required patterns are missing.

Windows 126-127: Stricter enforcement for Orion suite compliance.

Usage:
    python3 guard_ios_suite_style.py [--warn-only]

Options:
    --warn-only    Report violations as warnings instead of errors (for gradual migration)
"""
import sys
import re
import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
REPOS = ROOT / "repos"

# Required patterns in Swift files (Windows 126-127 stricter requirements)
REQUIRED_PATTERNS = [
    ("OrionAppShell", r"OrionAppShell\s*\("),
    ("OrionNavigationScaffold", r"OrionNavigationScaffold"),
    ("Runtime injected", r"OrionAppRuntime|\.environmentObject\s*\(\s*runtime"),
    ("Deep link router", r"OrionDeepLinkRouter|\.onOpenURL"),
    ("Smoke runner", r"\.smoke|OrionSmokeRunner"),
    ("Personalization settings", r"OrionPersonalizationSettingsView"),
    ("Backend configured", r"OrionBackend\s*\(|OrionEventEmitter\s*\("),
    ("Questionnaire integration", r"OrionQuestionnaireHostView|OrionQuestionnaireView"),
]

# Required directories
REQUIRED_DIRS = [
    "Settings",
    "DeepLinks",
]

# Warn-only patterns (not strict yet)
WARN_PATTERNS = [
    ("Raw systemName usage", r'Image\(systemName:\s*"[^"]+"\)'),
]

SKIP_DIRS = {"DerivedData", ".build", ".swiftpm", "Pods", "Carthage", "node_modules", ".git", "build"}

def should_skip(path: Path) -> bool:
    return any(part in SKIP_DIRS for part in path.parts)

def scan_swift_files(repo: Path) -> str:
    """Collect all Swift file contents."""
    content = []
    for swift_file in repo.rglob("*.swift"):
        if should_skip(swift_file):
            continue
        try:
            content.append(swift_file.read_text(errors="ignore"))
        except Exception:
            pass
    return "\n".join(content)

def check_required_patterns(text: str, repo_name: str) -> list:
    errors = []
    for name, pattern in REQUIRED_PATTERNS:
        if not re.search(pattern, text):
            errors.append(f"{repo_name}: missing required pattern '{name}'")
    return errors

def check_required_dirs(repo: Path, repo_name: str) -> list:
    errors = []
    for dir_name in REQUIRED_DIRS:
        found = any(p.name == dir_name for p in repo.rglob("*") if p.is_dir() and not should_skip(p))
        if not found:
            errors.append(f"{repo_name}: missing required directory '{dir_name}'")
    return errors

def check_warn_patterns(text: str, repo_name: str) -> list:
    warnings = []
    for name, pattern in WARN_PATTERNS:
        matches = re.findall(pattern, text)
        if matches:
            warnings.append(f"{repo_name}: WARN - found {len(matches)} instances of '{name}' (consider using suite components)")
    return warnings

def scan_repo(repo: Path) -> tuple:
    """Returns (errors, warnings)."""
    repo_name = repo.name
    errors = []
    warnings = []

    # Check if this looks like an iOS repo
    has_swift = list(repo.rglob("*.swift"))[:1]
    if not has_swift:
        return [], []  # Not an iOS repo or empty

    text = scan_swift_files(repo)

    errors.extend(check_required_patterns(text, repo_name))
    errors.extend(check_required_dirs(repo, repo_name))
    warnings.extend(check_warn_patterns(text, repo_name))

    return errors, warnings

def main():
    parser = argparse.ArgumentParser(
        description="iOS Suite Style Guard - Verifies OrionSuiteKit patterns"
    )
    parser.add_argument(
        "--warn-only",
        action="store_true",
        help="Report violations as warnings instead of errors (for gradual migration)"
    )
    args = parser.parse_args()

    if not REPOS.exists():
        print(f"ERROR: REPOS directory not found: {REPOS}")
        sys.exit(1)

    all_errors = []
    all_warnings = []

    # Find all ios-* repos
    ios_repos = [r for r in REPOS.iterdir() if r.is_dir() and r.name.startswith("ios-")]

    if not ios_repos:
        print("[guard_ios_suite_style] No ios-* repos found.")
        sys.exit(0)

    print(f"[guard_ios_suite_style] Scanning {len(ios_repos)} iOS repos...")
    if args.warn_only:
        print("[guard_ios_suite_style] Running in --warn-only mode (errors treated as warnings)")

    for repo in sorted(ios_repos):
        errors, warnings = scan_repo(repo)
        all_errors.extend(errors)
        all_warnings.extend(warnings)

    # In warn-only mode, convert errors to warnings
    if args.warn_only:
        all_warnings = all_errors + all_warnings
        all_errors = []

    # Print warnings
    if all_warnings:
        print("\nWarnings:")
        for w in all_warnings:
            print(f"  [WARN] {w}")

    # Print errors and fail if any
    if all_errors:
        print("\n[FAIL] iOS Suite Style Guard FAILED:\n")
        for e in all_errors:
            print(f"  [ERROR] {e}")
        print(f"\nTotal: {len(all_errors)} errors, {len(all_warnings)} warnings")
        print("\nRequired patterns (Windows 126-127):")
        for name, pattern in REQUIRED_PATTERNS:
            print(f"  - {name}: {pattern}")
        sys.exit(1)

    print(f"\n[PASS] iOS Suite Style Guard PASSED ({len(ios_repos)} repos, {len(all_warnings)} warnings)")
    sys.exit(0)

if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""
Suite Conformance Check for Orion iOS Apps

Scans all ios-* repos and checks for required markers:
- OrionTabShell usage
- PersonalizationSettingsView usage
- OnboardingShell usage
- /v1/profile/get reference
- /v1/events/ingest reference
- smoke event <app>.app_opened reference
"""
import re
import sys
from pathlib import Path

ROOT = Path("/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos")

IOS_REPO_PREFIX = "ios-"

REQUIRED_MARKERS = [
    ("OrionTabShell", re.compile(r"\bOrionTabShell\b")),
    ("PersonalizationSettingsView", re.compile(r"\bPersonalizationSettingsView\b")),
    ("OnboardingShell", re.compile(r"\bOnboardingShell\b")),
    ("/v1/profile/get", re.compile(r"/v1/profile/get")),
    ("/v1/events/ingest", re.compile(r"/v1/events/ingest")),
]

def required_smoke_event(app: str):
    return (f"{app}.app_opened", re.compile(rf"['\"]{re.escape(app)}\.app_opened['\"]"))

SCAN_EXTS = {".swift", ".m", ".mm", ".h", ".plist", ".pbxproj", ".xcconfig", ".json", ".md"}
SKIP_DIRS = {"DerivedData", ".build", ".swiftpm", "Pods", "Carthage", "node_modules", ".git", ".rag", "build"}

def iter_ios_repos():
    for p in ROOT.iterdir():
        if p.is_dir() and p.name.startswith(IOS_REPO_PREFIX):
            yield p

def should_skip(path: Path) -> bool:
    return any(part in SKIP_DIRS for part in path.parts)

def scan_repo(repo: Path, app: str):
    blobs = []
    for path in repo.rglob("*"):
        if not path.is_file():
            continue
        if should_skip(path):
            continue
        if path.suffix not in SCAN_EXTS:
            continue
        try:
            blobs.append(path.read_text(errors="ignore"))
        except Exception:
            pass
    haystack = "\n".join(blobs)

    missing = []
    for name, rx in REQUIRED_MARKERS:
        if not rx.search(haystack):
            missing.append(name)

    smoke_name, smoke_rx = required_smoke_event(app)
    if not smoke_rx.search(haystack):
        missing.append(smoke_name)

    return missing

def main():
    failures = []
    repos = list(iter_ios_repos())
    if not repos:
        print("[conformance] No ios-* repos found.")
        return 0

    for repo in repos:
        app = repo.name.replace("ios-", "")
        missing = scan_repo(repo, app)
        if missing:
            failures.append((repo.name, missing))

    if failures:
        print("[conformance] FAILED")
        for repo_name, missing in failures:
            print(f"  - {repo_name}: missing {len(missing)} markers")
            for m in missing:
                print(f"      * {m}")
        return 1

    print("[conformance] PASSED - all ios-* repos conform.")
    return 0

if __name__ == "__main__":
    sys.exit(main())

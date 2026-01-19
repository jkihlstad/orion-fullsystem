#!/usr/bin/env python3
"""
Generate repo_index.json for each repository in the ecosystem.
Creates structured manifests with endpoints, eventTypes, env vars, and key files.
"""

import os
import json
import re
from pathlib import Path

REPOS_DIR = Path(__file__).parent.parent / "repos"

REPOS = [
    "ios-finance", "ios-browser", "ios-dating", "ios-social-networking",
    "ios-tasks", "ios-calendar", "ios-email", "ios-communication",
    "ios-sleep", "ios-workouts", "ios-nutrition", "ios-dashboard",
    "edge-gateway-worker", "convex-ingestion-store", "brain-platform",
    "social-backend", "suite-contracts", "ecosystem-docs", "ios-sharedkit"
]

SKIP_DIRS = {".git", "node_modules", ".build", "DerivedData", ".swiftpm", "dist", "build", ".rag"}
SKIP_EXTS = {".png", ".jpg", ".jpeg", ".pdf", ".zip", ".mp4", ".mov", ".sqlite", ".db"}


def grep_patterns(repo_path: Path, pattern: str, max_hits: int = 200) -> list[str]:
    """Search for pattern in repo files, return matching file paths."""
    hits = set()
    for p in repo_path.rglob("*"):
        if p.is_dir():
            continue
        if any(seg in p.parts for seg in SKIP_DIRS):
            continue
        if p.suffix.lower() in SKIP_EXTS:
            continue
        try:
            txt = p.read_text(errors="ignore")
        except Exception:
            continue
        if re.search(pattern, txt):
            hits.add(str(p.relative_to(repo_path)))
            if len(hits) >= max_hits:
                break
    return sorted(hits)


def detect_build_commands(repo_path: Path) -> list[str]:
    """Detect build commands based on repo type."""
    if (repo_path / "Package.swift").exists():
        return ["swift build", "swift test"]
    if any(repo_path.glob("*.xcodeproj")) or any(repo_path.glob("*.xcworkspace")):
        return ["xcodebuild -scheme <SCHEME> -destination 'platform=iOS Simulator,name=iPhone 15' build"]
    if (repo_path / "wrangler.toml").exists():
        return ["npm install", "wrangler dev", "wrangler deploy"]
    if (repo_path / "convex").exists() or (repo_path / "convex.json").exists():
        return ["npm install", "npx convex dev", "npx convex deploy"]
    if (repo_path / "package.json").exists():
        return ["npm install", "npm run build", "npm test"]
    return ["(define build commands)"]


def find_key_files(repo_path: Path) -> list[str]:
    """Find important files in the repo."""
    candidates = [
        "README.md", "RUNBOOK.md", "ARCHITECTURE.md",
        "Package.swift", "package.json", "wrangler.toml",
        "src/index.ts", "src/main.ts", "src/app.ts",
        "convex/schema.ts", "convex/_generated/api.d.ts",
        "Sources/SharedKit/SharedKit.swift",
    ]
    found = []
    for candidate in candidates:
        if (repo_path / candidate).exists():
            found.append(candidate)
    return found


def generate_index(name: str, repo_path: Path) -> dict:
    """Generate repo index for a single repository."""
    # Detect endpoints (look for /v1/ patterns)
    endpoint_files = grep_patterns(repo_path, r'["\']\/v1\/[a-zA-Z0-9\/_-]+["\']', max_hits=50)

    # Detect event types (look for app.eventname patterns)
    event_type_files = grep_patterns(repo_path, r'["\'][a-z]+\.[a-z_]+["\']', max_hits=80)

    # Detect env var usage
    env_var_files = grep_patterns(
        repo_path,
        r'process\.env\.[A-Z0-9_]+|env\.[A-Z0-9_]+|c\.env\.[A-Z0-9_]+',
        max_hits=80
    )

    return {
        "repo": name,
        "path": str(repo_path),
        "generatedAt": __import__("datetime").datetime.now().isoformat(),
        "typeHints": {
            "isSwift": (repo_path / "Package.swift").exists(),
            "isXcode": bool(list(repo_path.glob("*.xcodeproj")) or list(repo_path.glob("*.xcworkspace"))),
            "isWrangler": (repo_path / "wrangler.toml").exists(),
            "isConvex": (repo_path / "convex").exists() or (repo_path / "convex.json").exists(),
            "isNode": (repo_path / "package.json").exists(),
        },
        "buildCommands": detect_build_commands(repo_path),
        "keyFiles": find_key_files(repo_path),
        "likelyEndpointFiles": endpoint_files,
        "likelyEventTypeFiles": event_type_files,
        "likelyEnvVarFiles": env_var_files,
    }


def main():
    print(f"Scanning repos in: {REPOS_DIR}")

    for name in REPOS:
        repo_path = REPOS_DIR / name
        if not repo_path.exists():
            print(f"  SKIP (missing): {name}")
            continue

        rag_dir = repo_path / ".rag"
        rag_dir.mkdir(exist_ok=True)

        index = generate_index(name, repo_path)
        output_path = rag_dir / "repo_index.json"
        output_path.write_text(json.dumps(index, indent=2))

        print(f"  OK: {name}/.rag/repo_index.json")

    print("\nDone!")


if __name__ == "__main__":
    main()

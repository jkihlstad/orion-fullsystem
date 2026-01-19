#!/usr/bin/env python3
"""
Window 81: Drop-in gen_repo_docs.py template.
Generates docs/index.json, docs/briefs/*.md, and docs/endpoints/*.md.

Copy this file to <repo>/tools/gen_repo_docs.py and run:
  python tools/gen_repo_docs.py

Features:
- Incremental writes (SHA256 hash comparison)
- MAX_DOC_BYTES = 30000 hard cap
- Generates from docs/_routes.json if present
"""

import json
import hashlib
import subprocess
from pathlib import Path
from datetime import datetime, timezone
from typing import Optional, List, Dict, Any

# ============================================================================
# Configuration
# ============================================================================

SCRIPT_DIR = Path(__file__).parent
REPO_ROOT = SCRIPT_DIR.parent
DOCS_DIR = REPO_ROOT / "docs"
BRIEFS_DIR = DOCS_DIR / "briefs"
ENDPOINTS_DIR = DOCS_DIR / "endpoints"

MAX_DOC_BYTES = 30000
README_EXCERPT_LINES = 120

# Authoritative paths for this repo (customize per repo)
AUTHORITATIVE_PATHS = [
    "src/",
    "README.md",
    "package.json",
]

# ============================================================================
# Helper Functions
# ============================================================================

def now_iso() -> str:
    """Return current UTC timestamp in ISO format."""
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def sha256_bytes(data: bytes) -> str:
    """Return SHA256 hex digest of bytes."""
    return hashlib.sha256(data).hexdigest()


def safe_read(path: Path, max_bytes: int = MAX_DOC_BYTES) -> str:
    """Read file with size limit. Returns empty string on error."""
    try:
        if not path.exists():
            return ""
        content = path.read_bytes()[:max_bytes]
        return content.decode("utf-8", errors="replace")
    except Exception:
        return ""


def git_commit() -> str:
    """Get current git commit hash. Returns 'unknown' on error."""
    try:
        result = subprocess.run(
            ["git", "rev-parse", "HEAD"],
            cwd=REPO_ROOT,
            capture_output=True,
            text=True,
            timeout=5
        )
        return result.stdout.strip() if result.returncode == 0 else "unknown"
    except Exception:
        return "unknown"


def incremental_write(path: Path, content: str) -> bool:
    """
    Write file only if content changed (SHA256 comparison).
    Returns True if file was written, False if unchanged.
    """
    content_bytes = content.encode("utf-8")

    # Enforce size cap
    if len(content_bytes) > MAX_DOC_BYTES:
        content_bytes = content_bytes[:MAX_DOC_BYTES]
        content = content_bytes.decode("utf-8", errors="replace")

    new_hash = sha256_bytes(content_bytes)

    if path.exists():
        existing_hash = sha256_bytes(path.read_bytes())
        if existing_hash == new_hash:
            return False

    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    return True


def summarize_tree(root: Path, max_depth: int = 2) -> Dict[str, Any]:
    """
    Generate a small summary of repo shape.
    Returns dict with top-level dirs and file counts.
    """
    summary = {
        "top_dirs": [],
        "total_files": 0,
        "file_types": {}
    }

    try:
        for item in sorted(root.iterdir()):
            if item.name.startswith("."):
                continue
            if item.is_dir():
                summary["top_dirs"].append(item.name)

        # Count files by extension (limit depth for performance)
        for f in root.rglob("*"):
            if f.is_file() and not any(p.startswith(".") for p in f.parts):
                summary["total_files"] += 1
                ext = f.suffix.lower() or "(no ext)"
                summary["file_types"][ext] = summary["file_types"].get(ext, 0) + 1
    except Exception:
        pass

    return summary


def get_repo_name() -> str:
    """Get repository name from folder."""
    return REPO_ROOT.name


# ============================================================================
# Document Generators
# ============================================================================

def generate_index_json() -> Dict[str, Any]:
    """Generate docs/index.json content."""
    tree = summarize_tree(REPO_ROOT)

    # Build items list from key files
    items = []
    for auth_path in AUTHORITATIVE_PATHS:
        p = REPO_ROOT / auth_path
        if p.exists():
            if p.is_dir():
                items.append({"path": auth_path, "tags": ["directory", "authoritative"]})
            else:
                items.append({"path": auth_path, "tags": ["file", "authoritative"]})

    # Add detected files
    for ext, count in sorted(tree["file_types"].items(), key=lambda x: -x[1])[:10]:
        items.append({"path": f"*{ext}", "tags": ["pattern"], "count": count})

    return {
        "repo": get_repo_name(),
        "generatedAt": now_iso(),
        "commit": git_commit(),
        "items": items,
        "authoritativePaths": AUTHORITATIVE_PATHS,
        "summary": {
            "topDirs": tree["top_dirs"][:15],
            "totalFiles": tree["total_files"]
        }
    }


def generate_system_md() -> str:
    """Generate docs/briefs/system.md with README excerpt and authoritative paths."""
    lines = []
    lines.append(f"# System Brief: {get_repo_name()}")
    lines.append("")
    lines.append(f"_Auto-generated on {now_iso()}_")
    lines.append("")

    # README excerpt
    readme_path = REPO_ROOT / "README.md"
    readme_content = safe_read(readme_path)
    if readme_content:
        readme_lines = readme_content.split("\n")[:README_EXCERPT_LINES]
        lines.append("## README Excerpt")
        lines.append("")
        lines.append("```markdown")
        lines.extend(readme_lines)
        lines.append("```")
        lines.append("")
    else:
        lines.append("## README")
        lines.append("")
        lines.append("_No README.md found_")
        lines.append("")

    # Authoritative paths
    lines.append("## Authoritative Paths")
    lines.append("")
    lines.append("These paths are the source of truth for this repository:")
    lines.append("")
    for p in AUTHORITATIVE_PATHS:
        full_path = REPO_ROOT / p
        exists = "exists" if full_path.exists() else "missing"
        lines.append(f"- `{p}` ({exists})")
    lines.append("")

    # Tree summary
    tree = summarize_tree(REPO_ROOT)
    lines.append("## Repository Structure")
    lines.append("")
    lines.append(f"- **Total files**: {tree['total_files']}")
    lines.append(f"- **Top directories**: {', '.join(tree['top_dirs'][:10])}")
    lines.append("")

    return "\n".join(lines)


def generate_how_to_run_md() -> str:
    """Generate docs/briefs/how_to_run.md with common commands."""
    lines = []
    lines.append(f"# How to Run: {get_repo_name()}")
    lines.append("")
    lines.append(f"_Auto-generated on {now_iso()}_")
    lines.append("")

    lines.append("## Prerequisites")
    lines.append("")
    lines.append("- Node.js (check `.nvmrc` or `package.json` for version)")
    lines.append("- npm or yarn")
    lines.append("")

    lines.append("## Common Commands")
    lines.append("")
    lines.append("```bash")
    lines.append("# Install dependencies")
    lines.append("npm i")
    lines.append("")
    lines.append("# Run tests")
    lines.append("npm test")
    lines.append("")
    lines.append("# Lint code")
    lines.append("npm run lint")
    lines.append("")
    lines.append("# Build project")
    lines.append("npm run build")
    lines.append("```")
    lines.append("")

    # Check package.json for actual scripts
    pkg_path = REPO_ROOT / "package.json"
    pkg_content = safe_read(pkg_path)
    if pkg_content:
        try:
            pkg = json.loads(pkg_content)
            scripts = pkg.get("scripts", {})
            if scripts:
                lines.append("## Available Scripts (from package.json)")
                lines.append("")
                lines.append("| Script | Command |")
                lines.append("|--------|---------|")
                for name, cmd in sorted(scripts.items())[:20]:
                    cmd_escaped = cmd.replace("|", "\\|")[:60]
                    lines.append(f"| `{name}` | `{cmd_escaped}` |")
                lines.append("")
        except json.JSONDecodeError:
            pass

    lines.append("## Development")
    lines.append("")
    lines.append("```bash")
    lines.append("# Start development server (if applicable)")
    lines.append("npm run dev")
    lines.append("")
    lines.append("# Watch mode")
    lines.append("npm run watch")
    lines.append("```")
    lines.append("")

    return "\n".join(lines)


def generate_endpoint_md(route: Dict[str, Any]) -> str:
    """Generate a single endpoint markdown doc."""
    method = route.get("method", "GET")
    path = route.get("path", "/unknown")
    auth = route.get("auth", "none")
    purpose = route.get("purpose", "No description provided")

    lines = []
    lines.append(f"# {method} {path}")
    lines.append("")
    lines.append(f"_Auto-generated on {now_iso()}_")
    lines.append("")

    lines.append("## Overview")
    lines.append("")
    lines.append(f"- **Method**: `{method}`")
    lines.append(f"- **Path**: `{path}`")
    lines.append(f"- **Authentication**: `{auth}`")
    lines.append("")

    lines.append("## Purpose")
    lines.append("")
    lines.append(purpose)
    lines.append("")

    # Request
    lines.append("## Request")
    lines.append("")
    if route.get("request"):
        lines.append("```json")
        lines.append(json.dumps(route["request"], indent=2))
        lines.append("```")
    else:
        lines.append("_Request body varies by use case. See implementation for details._")
    lines.append("")

    # Response
    lines.append("## Response")
    lines.append("")
    if route.get("response"):
        lines.append("```json")
        lines.append(json.dumps(route["response"], indent=2))
        lines.append("```")
    else:
        lines.append("```json")
        lines.append('{ "ok": true, "data": "..." }')
        lines.append("```")
    lines.append("")

    # Errors
    lines.append("## Errors")
    lines.append("")
    if route.get("errors"):
        for err in route["errors"]:
            lines.append(f"- **{err.get('code', 'ERROR')}**: {err.get('message', 'Unknown error')}")
    else:
        lines.append("| Status | Description |")
        lines.append("|--------|-------------|")
        lines.append("| 400 | Bad Request - Invalid input |")
        lines.append("| 401 | Unauthorized - Missing or invalid auth |")
        lines.append("| 403 | Forbidden - Insufficient permissions |")
        lines.append("| 404 | Not Found - Resource does not exist |")
        lines.append("| 500 | Internal Server Error |")
    lines.append("")

    return "\n".join(lines)


def path_to_filename(path: str) -> str:
    """Convert API path to safe filename."""
    # /v1/events/ingest -> v1_events_ingest.md
    clean = path.strip("/").replace("/", "_").replace("*", "wildcard")
    # Remove any unsafe chars
    clean = "".join(c if c.isalnum() or c == "_" else "_" for c in clean)
    return f"{clean}.md"


# ============================================================================
# Main
# ============================================================================

def main():
    print(f"Generating docs for: {get_repo_name()}")
    print(f"  Repo root: {REPO_ROOT}")
    print(f"  Docs dir: {DOCS_DIR}")
    print()

    # Ensure directories exist
    DOCS_DIR.mkdir(parents=True, exist_ok=True)
    BRIEFS_DIR.mkdir(parents=True, exist_ok=True)
    ENDPOINTS_DIR.mkdir(parents=True, exist_ok=True)

    written = 0
    unchanged = 0

    # 1. Generate docs/index.json
    index_path = DOCS_DIR / "index.json"
    index_content = json.dumps(generate_index_json(), indent=2)
    if incremental_write(index_path, index_content):
        print(f"  WRITE: {index_path.relative_to(REPO_ROOT)}")
        written += 1
    else:
        print(f"  UNCHANGED: {index_path.relative_to(REPO_ROOT)}")
        unchanged += 1

    # 2. Generate docs/briefs/system.md
    system_path = BRIEFS_DIR / "system.md"
    if incremental_write(system_path, generate_system_md()):
        print(f"  WRITE: {system_path.relative_to(REPO_ROOT)}")
        written += 1
    else:
        print(f"  UNCHANGED: {system_path.relative_to(REPO_ROOT)}")
        unchanged += 1

    # 3. Generate docs/briefs/how_to_run.md
    how_to_run_path = BRIEFS_DIR / "how_to_run.md"
    if incremental_write(how_to_run_path, generate_how_to_run_md()):
        print(f"  WRITE: {how_to_run_path.relative_to(REPO_ROOT)}")
        written += 1
    else:
        print(f"  UNCHANGED: {how_to_run_path.relative_to(REPO_ROOT)}")
        unchanged += 1

    # 4. Generate docs/endpoints/*.md from docs/_routes.json
    routes_path = DOCS_DIR / "_routes.json"
    if routes_path.exists():
        print()
        print(f"  Found _routes.json, generating endpoint docs...")
        try:
            routes_content = safe_read(routes_path)
            routes = json.loads(routes_content)

            for route in routes.get("routes", []):
                filename = path_to_filename(route.get("path", "/unknown"))
                endpoint_path = ENDPOINTS_DIR / filename
                endpoint_content = generate_endpoint_md(route)

                if incremental_write(endpoint_path, endpoint_content):
                    print(f"  WRITE: {endpoint_path.relative_to(REPO_ROOT)}")
                    written += 1
                else:
                    print(f"  UNCHANGED: {endpoint_path.relative_to(REPO_ROOT)}")
                    unchanged += 1
        except json.JSONDecodeError as e:
            print(f"  ERROR: Failed to parse _routes.json: {e}")
    else:
        print()
        print(f"  No _routes.json found, skipping endpoint docs")

    print()
    print(f"Done. Written: {written}, Unchanged: {unchanged}")


if __name__ == "__main__":
    main()

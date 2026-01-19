#!/usr/bin/env python3
"""
Generate REPOS/<repo>.md documentation from .rag/repo_index.json
Auto-generated docs that stay current with the codebase.
"""

import json
from pathlib import Path
from datetime import datetime, timezone

SCRIPT_DIR = Path(__file__).parent
REPOS_DIR = SCRIPT_DIR.parent / "repos"
DOCS_DIR = REPOS_DIR / "ecosystem-docs"
OUT_DIR = DOCS_DIR / "REPOS"

REPO_NAMES = [
    "ios-finance", "ios-browser", "ios-dating", "ios-social-networking",
    "ios-tasks", "ios-calendar", "ios-email", "ios-communication",
    "ios-sleep", "ios-workouts", "ios-nutrition", "ios-dashboard",
    "edge-gateway-worker", "convex-ingestion-store", "brain-platform",
    "social-backend", "suite-contracts", "ios-sharedkit"
]

def read_json(p: Path):
    try:
        return json.loads(p.read_text())
    except Exception:
        return None

def md_escape(s: str) -> str:
    return (s or "").replace("<", "&lt;").replace(">", "&gt;")

def main():
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    now = datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")

    generated = 0
    for name in REPO_NAMES:
        repo = REPOS_DIR / name
        idxp = repo / ".rag" / "repo_index.json"
        idx = read_json(idxp)

        if not idx:
            print(f"  SKIP (no index): {name}")
            continue

        build = idx.get("buildCommands", [])
        key = idx.get("keyFiles", [])
        envf = idx.get("likelyEnvVarFiles", [])
        endpoints = idx.get("likelyEndpointFiles", [])
        events = idx.get("likelyEventTypeFiles", [])
        hints = idx.get("typeHints", {})

        lines = []
        lines.append(f"# Repo: `{name}`")
        lines.append("")
        lines.append(f"_Auto-generated from `{name}/.rag/repo_index.json` on {now}_")
        lines.append("")

        # Type hints
        lines.append("## Type Hints")
        lines.append("")
        lines.append("| Type | Value |")
        lines.append("|------|-------|")
        lines.append(f"| Swift/iOS | `{hints.get('isSwift', False)}` |")
        lines.append(f"| Xcode Project | `{hints.get('isXcode', False)}` |")
        lines.append(f"| Cloudflare Wrangler | `{hints.get('isWrangler', False)}` |")
        lines.append(f"| Convex | `{hints.get('isConvex', False)}` |")
        lines.append(f"| Node.js | `{hints.get('isNode', False)}` |")
        lines.append("")

        # Key files
        lines.append("## Key Files")
        lines.append("")
        if key:
            for k in key:
                lines.append(f"- `{md_escape(k)}`")
        else:
            lines.append("- _(none detected)_")
        lines.append("")

        # Build commands
        lines.append("## Build / Run Commands")
        lines.append("")
        if build:
            lines.append("```bash")
            for c in build:
                lines.append(c)
            lines.append("```")
        else:
            lines.append("- _(not detected)_")
        lines.append("")

        # Endpoints
        lines.append("## Likely Endpoint Files")
        lines.append("")
        if endpoints:
            for p in endpoints[:30]:
                lines.append(f"- `{md_escape(p)}`")
            if len(endpoints) > 30:
                lines.append(f"- _... and {len(endpoints) - 30} more_")
        else:
            lines.append("- _(none detected)_")
        lines.append("")

        # Event types
        lines.append("## Likely EventType Files")
        lines.append("")
        if events:
            for p in events[:30]:
                lines.append(f"- `{md_escape(p)}`")
            if len(events) > 30:
                lines.append(f"- _... and {len(events) - 30} more_")
        else:
            lines.append("- _(none detected)_")
        lines.append("")

        # Env vars
        lines.append("## Likely Environment Variable Files")
        lines.append("")
        if envf:
            for p in envf[:20]:
                lines.append(f"- `{md_escape(p)}`")
            if len(envf) > 20:
                lines.append(f"- _... and {len(envf) - 20} more_")
        else:
            lines.append("- _(none detected)_")
        lines.append("")

        # Related docs
        lines.append("## Related Documentation")
        lines.append("")
        lines.append("- See [SYSTEM_MAP.md](../SYSTEM_MAP.md) for ecosystem overview")
        lines.append("- See [CONTRACTS.md](../CONTRACTS.md) for canonical contracts")
        lines.append("- See [DECISIONS.md](../DECISIONS.md) for architecture decisions")
        lines.append("- Related ADRs: ADR-0001 (Gateway entrypoint), ADR-0002 (Registry-driven policy)")
        lines.append("")

        # Notes
        lines.append("## Notes")
        lines.append("")
        lines.append("- This doc is auto-generated. To improve detection, update `tools/gen_repo_indexes.py`.")
        lines.append("- Canonical contracts live in `suite-contracts` and `registry.json`.")
        lines.append("")

        outp = OUT_DIR / f"{name}.md"
        outp.write_text("\n".join(lines), encoding="utf-8")
        print(f"  OK: {outp.relative_to(REPOS_DIR)}")
        generated += 1

    print(f"\nGenerated {generated} repo docs")

if __name__ == "__main__":
    main()

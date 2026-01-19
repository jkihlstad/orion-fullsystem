#!/usr/bin/env python3
import json
from pathlib import Path
from datetime import datetime, timezone

BASE = Path("/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos")
DOCS_REPO = BASE / "ecosystem-docs"

REPOS = [
    "ios-finance", "ios-browser", "ios-dating", "ios-social-networking", "ios-tasks", "ios-calendar", "ios-email",
    "ios-communication", "ios-sleep", "ios-workouts", "ios-nutrition", "ios-dashboard",
    "edge-gateway-worker", "convex-ingestion-store", "brain-platform", "social-backend", "suite-contracts"
]

MAX_FILES = 30
MAX_ENDPOINT_FILES = 30
MAX_EVENT_FILES = 30
MAX_ENV_FILES = 30
MAX_KEY_FILES = 25

def load_json(p: Path):
    try:
        return json.loads(p.read_text())
    except Exception:
        return None

def main():
    now = datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")

    for name in REPOS:
        repo = BASE / name
        if not repo.exists():
            print(f"[SKIP] repo not found: {name}")
            continue

        idxp = repo / ".rag" / "repo_index.json"
        idx = load_json(idxp)

        ragdir = repo / ".rag"
        ragdir.mkdir(exist_ok=True)

        # Handle case where index doesn't exist yet
        if not idx:
            idx = {}
            print(f"[WARN] missing index: {idxp}, generating minimal brief")

        key = (idx.get("keyFiles") or [])[:MAX_KEY_FILES]
        build = idx.get("buildCommands") or []
        envf = (idx.get("likelyEnvVarFiles") or [])[:MAX_ENV_FILES]
        endpoints = (idx.get("likelyEndpointFiles") or [])[:MAX_ENDPOINT_FILES]
        events = (idx.get("likelyEventTypeFiles") or [])[:MAX_EVENT_FILES]
        hints = idx.get("typeHints") or {}

        # Purpose line heuristics
        purpose_map = {
            "ios-finance": "iOS SwiftUI app for personal finance management with AI-powered insights.",
            "ios-browser": "iOS SwiftUI browser app with AI agents and backend integration.",
            "ios-dating": "iOS SwiftUI dating app.",
            "ios-social-networking": "iOS SwiftUI social networking app.",
            "ios-tasks": "iOS SwiftUI task management app.",
            "ios-calendar": "iOS SwiftUI calendar app.",
            "ios-email": "iOS SwiftUI email client with Convex backend and workers.",
            "ios-communication": "iOS SwiftUI communication/messaging app.",
            "ios-sleep": "iOS SwiftUI sleep tracking app.",
            "ios-workouts": "iOS SwiftUI workout tracking app.",
            "ios-nutrition": "iOS SwiftUI nutrition tracking app.",
            "ios-dashboard": "iOS SwiftUI dashboard app — central hub for the Orion ecosystem.",
            "edge-gateway-worker": "Cloudflare Worker API gateway (auth/consent/audit/fanout).",
            "convex-ingestion-store": "Convex-based ingestion and storage service for events.",
            "brain-platform": "Neural brain platform with Convex, vector DB, and AI services.",
            "social-backend": "Social engine backend with Convex and neural platform integration.",
            "suite-contracts": "Canonical contracts + registry.json (eventType policy)."
        }
        purpose = purpose_map.get(name, "Backend/service repo.")

        md = []
        md.append(f"# Repo Brief: `{name}`")
        md.append(f"_Auto-generated (overwritten) on {now}_")
        md.append("")
        md.append(f"**Purpose:** {purpose}")
        md.append("")
        md.append("## Type hints")
        md.append(f"- Swift/iOS: `{hints.get('isSwift', False)}`")
        md.append(f"- Cloudflare Wrangler: `{hints.get('isWrangler', False)}`")
        md.append(f"- Convex: `{hints.get('isConvex', False)}`")
        md.append("")
        md.append("## Build / run commands")
        for c in build[:10]:
            md.append(f"- `{c}`")
        if not build:
            md.append("- (not detected)")
        md.append("")
        md.append("## Key files")
        for k in key[:MAX_FILES]:
            md.append(f"- `{k}`")
        if not key:
            md.append("- (none detected)")
        md.append("")
        md.append("## Likely endpoint-related files (heuristic)")
        for p in endpoints[:MAX_FILES]:
            md.append(f"- `{p}`")
        if not endpoints:
            md.append("- (none detected)")
        md.append("")
        md.append("## Likely eventType-related files (heuristic)")
        for p in events[:MAX_FILES]:
            md.append(f"- `{p}`")
        if not events:
            md.append("- (none detected)")
        md.append("")
        md.append("## Likely env var usage files (names only; no secrets)")
        for p in envf[:MAX_FILES]:
            md.append(f"- `{p}`")
        if not envf:
            md.append("- (none detected)")
        md.append("")
        md.append("## Integration reminders (canonical)")
        md.append("- Canonical contracts and registry live in `suite-contracts`.")
        md.append("- Gateway is the single entrypoint for edge apps (`edge-gateway-worker`).")
        md.append("- Canonical system overview lives in `ecosystem-docs/SYSTEM_MAP.md`.")
        md.append("")

        out = ragdir / "repo_brief.md"
        out.write_text("\n".join(md), encoding="utf-8")
        print(f"[OK] wrote {name}/.rag/repo_brief.md")

if __name__ == "__main__":
    main()

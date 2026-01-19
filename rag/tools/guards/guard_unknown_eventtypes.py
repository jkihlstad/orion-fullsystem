#!/usr/bin/env python3
import json, re, subprocess, sys
from pathlib import Path

BASE = Path("/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos")
REGISTRY = BASE / "suite-contracts" / "registry" / "registry.json"

EVENT_RE = re.compile(r'["\']([a-z]+(?:-[a-z]+)*)\.[a-z0-9_]+["\']')

def git(*args):
    return subprocess.check_output(["git", *args], text=True)

def load_registry():
    data = json.loads(REGISTRY.read_text())
    return set(data.get("eventTypes", {}).keys())

def staged_files():
    out = git("diff", "--cached", "--name-only")
    return [p for p in out.splitlines() if p.strip()]

def staged_content(path):
    try:
        return git("show", f":{path}")
    except Exception:
        return ""

def main():
    if not REGISTRY.exists():
        print(f"[guard] registry not found: {REGISTRY}")
        sys.exit(0)

    known = load_registry()
    files = staged_files()
    if not files:
        sys.exit(0)

    FULL_RE = re.compile(r'["\']([a-z]+(?:-[a-z]+)*)\.([a-z0-9_]+)["\']')
    event_types = set()
    for f in files:
        if any(seg in f for seg in ["node_modules","DerivedData","dist","build",".swiftpm",".build"]):
            continue
        txt = staged_content(f)
        for m in FULL_RE.finditer(txt):
            event_types.add(f"{m.group(1)}.{m.group(2)}")

    unknown = sorted([e for e in event_types if e not in known])

    if unknown:
        print("\n[guard] Unknown eventTypes detected (not in suite-contracts/registry/registry.json):")
        for e in unknown[:50]:
            print(f"  - {e}")
        print("\nFix: add to registry.json (and types) before committing.")
        sys.exit(1)

    sys.exit(0)

if __name__ == "__main__":
    main()

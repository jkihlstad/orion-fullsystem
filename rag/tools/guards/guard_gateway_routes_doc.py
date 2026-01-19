#!/usr/bin/env python3
import re, subprocess, sys
from pathlib import Path

BASE = Path("/Users/tonyakihlstadius/Documents/Orion/Orion Codebase RAG/repos")
DOC = BASE / "ecosystem-docs" / "GATEWAY_API.md"

def git(*args):
    return subprocess.check_output(["git", *args], text=True)

def staged_files():
    out = git("diff", "--cached", "--name-only")
    return [p for p in out.splitlines() if p.strip()]

def staged_text(path):
    try:
        return git("show", f":{path}")
    except Exception:
        return ""

def main():
    files = staged_files()
    if not files:
        sys.exit(0)

    # Only enforce inside edge-gateway-worker repo
    repo = subprocess.check_output(["git","rev-parse","--show-toplevel"], text=True).strip()
    repo_name = Path(repo).name
    if repo_name != "edge-gateway-worker":
        sys.exit(0)

    touched_routes = any(p.startswith("src/") and p.endswith(".ts") for p in files)
    if not touched_routes:
        sys.exit(0)

    endpoint_re = re.compile(r'["\'](\/v1\/[a-zA-Z0-9\/_-]+)["\']')
    endpoints = set()
    for f in files:
        if f.endswith(".ts") and f.startswith("src/"):
            txt = staged_text(f)
            for m in endpoint_re.finditer(txt):
                endpoints.add(m.group(1))

    local_doc = Path("DOCS_GATEWAY_API.md")
    local_doc_staged = any(p == "DOCS_GATEWAY_API.md" for p in files)

    if endpoints and not local_doc_staged:
        if local_doc.exists():
            doc_txt = staged_text("DOCS_GATEWAY_API.md")
            missing = [e for e in endpoints if e not in doc_txt]
            if missing:
                print("\n[guard] Gateway routes found in staged code but missing in DOCS_GATEWAY_API.md:")
                for e in missing[:50]:
                    print(f"  - {e}")
                print("\nFix: update edge-gateway-worker/DOCS_GATEWAY_API.md and stage it.")
                sys.exit(1)
        else:
            print("\n[guard] Route changes detected. Create and stage edge-gateway-worker/DOCS_GATEWAY_API.md")
            print("Include every /v1/... endpoint and auth rules.")
            sys.exit(1)

    sys.exit(0)

if __name__ == "__main__":
    main()

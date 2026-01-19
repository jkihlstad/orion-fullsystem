#!/usr/bin/env python3
"""
Lightweight Impact Analyzer
Answers: "What breaks if I change X?"

Uses:
- .rag/repo_index.json
- .rag/symbols.json
- suite-contracts/registry/registry.json
- Fast text scanning

Usage:
  python3 impact.py "EventEnvelope"
  python3 impact.py --symbol OutboxUploader
  python3 impact.py --event finance.receipt_uploaded
  python3 impact.py --endpoint /v1/events/mine
  python3 impact.py --file suite-contracts/registry/registry.json
"""

import argparse
import json
import re
from pathlib import Path
from collections import defaultdict

SCRIPT_DIR = Path(__file__).parent
BASE = SCRIPT_DIR.parent / "repos"

REPO_IGNORE = {".git", "node_modules", "DerivedData", "dist", "build", ".swiftpm", ".build", ".rag"}
SKIP_EXTS = {".png", ".jpg", ".jpeg", ".pdf", ".zip", ".mp4", ".mov", ".sqlite", ".db", ".ico"}


def is_text_file(p: Path) -> bool:
    if p.is_dir():
        return False
    if any(seg in p.parts for seg in REPO_IGNORE):
        return False
    if p.suffix.lower() in SKIP_EXTS:
        return False
    return True


def load_json(path: Path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        try:
            return json.loads(path.read_text(errors="ignore"))
        except Exception:
            return None


def iter_repos():
    for repo in BASE.iterdir():
        if repo.is_dir() and not repo.name.startswith("."):
            yield repo


def scan_repo(repo: Path, pattern: re.Pattern, max_hits: int = 100):
    """Scan repo for pattern matches, return hits with context."""
    hits = []
    for p in repo.rglob("*"):
        if not is_text_file(p):
            continue
        try:
            txt = p.read_text(errors="ignore")
        except Exception:
            continue

        for m in pattern.finditer(txt):
            # Calculate line number
            line = txt.count("\n", 0, m.start()) + 1
            # Extract snippet with context
            start = max(0, m.start() - 60)
            end = min(len(txt), m.end() + 80)
            snippet = txt[start:end].replace("\n", " ").strip()
            if len(snippet) > 120:
                snippet = snippet[:120] + "..."

            hits.append({
                "repo": repo.name,
                "path": str(p.relative_to(repo)),
                "line": line,
                "snippet": snippet
            })

            if len(hits) >= max_hits:
                return hits
    return hits


def search_symbols(repo: Path, term: str):
    """Search symbols.json for matching symbols."""
    symp = repo / ".rag" / "symbols.json"
    data = load_json(symp) or {}

    out = []
    term_lower = term.lower()
    for s in data.get("symbols", []):
        symbol = s.get("symbol", "")
        if term_lower in symbol.lower():
            out.append({
                "repo": repo.name,
                "path": s.get("path"),
                "line": s.get("line"),
                "kind": s.get("kind"),
                "symbol": symbol
            })
    return out[:50]


def search_registry(term: str):
    """Search registry.json for event type references."""
    registry_path = BASE / "suite-contracts" / "registry" / "registry.json"
    if not registry_path.exists():
        # Try alternate location
        registry_path = BASE / "ios-sharedkit" / "Sources" / "SharedKit" / "Resources" / "registry.json"

    data = load_json(registry_path)
    if not data:
        return []

    hits = []
    event_types = data.get("eventTypes", {})
    term_lower = term.lower()

    for event_type, policy in event_types.items():
        if term_lower in event_type.lower():
            hits.append({
                "eventType": event_type,
                "policy": policy,
                "source": str(registry_path)
            })

    return hits


def print_results(term: str, by_repo: dict, sym_by_repo: dict, registry_hits: list):
    """Print formatted results."""
    print("\n" + "=" * 60)
    print("IMPACT ANALYZER")
    print("=" * 60)
    print(f"\nSearching for: {term}\n")

    # Registry hits
    if registry_hits:
        print("## Registry Matches (suite-contracts)")
        print("-" * 40)
        for h in registry_hits:
            print(f"  EventType: {h['eventType']}")
            policy = h['policy']
            print(f"    consentScope: {policy.get('consentScope', 'N/A')}")
            print(f"    privacyScope: {policy.get('defaultPrivacyScope', 'N/A')}")
            print(f"    fanoutTargets: {policy.get('fanoutTargets', [])}")
        print()

    # Symbol matches
    if sym_by_repo:
        print("## Symbol Matches")
        print("-" * 40)
        for repo in sorted(sym_by_repo.keys()):
            print(f"\n### {repo}")
            for h in sym_by_repo[repo][:15]:
                kind = h.get('kind') or '?'
                print(f"  [{kind}] {h['symbol']} @ {h['path']}:{h.get('line', '?')}")
        print()

    # Text matches
    if by_repo:
        print("## Text Matches")
        print("-" * 40)
        for repo in sorted(by_repo.keys()):
            print(f"\n### {repo} ({len(by_repo[repo])} hits)")
            for h in by_repo[repo][:10]:
                print(f"  {h['path']}:{h['line']}")
                print(f"    {h['snippet']}")
        print()

    total_repos = len(set(list(by_repo.keys()) + list(sym_by_repo.keys())))
    print(f"\n## Summary")
    print("-" * 40)
    print(f"  Repos impacted: {total_repos}")
    print(f"  Registry matches: {len(registry_hits)}")
    print(f"  Symbol matches: {sum(len(v) for v in sym_by_repo.values())}")
    print(f"  Text matches: {sum(len(v) for v in by_repo.values())}")

    # Recommended edit order
    print("\n## Recommended Edit Order")
    print("-" * 40)
    print("  1. suite-contracts (types + registry.json)")
    print("  2. ios-sharedkit (if shared iOS code affected)")
    print("  3. edge-gateway-worker (policy enforcement + endpoints)")
    print("  4. convex-ingestion-store / brain-platform / social-backend")
    print("  5. ios-* apps (producers)")
    print("  6. ios-dashboard (consumers + UI)")
    print()


def main():
    parser = argparse.ArgumentParser(
        description="Lightweight Impact Analyzer - find what breaks if you change X"
    )
    parser.add_argument("query", nargs="?", help="Free-form search term")
    parser.add_argument("--symbol", "-s", help="Search for symbol name (uses symbols.json)")
    parser.add_argument("--event", "-e", help="Search for eventType (e.g., finance.receipt_uploaded)")
    parser.add_argument("--endpoint", "-p", help="Search for endpoint path (e.g., /v1/events/mine)")
    parser.add_argument("--file", "-f", help="Search for file references")
    parser.add_argument("--max", type=int, default=100, help="Max matches per repo (default: 100)")
    parser.add_argument("--verbose", "-v", action="store_true", help="Show more details")

    args = parser.parse_args()

    # Determine search term
    term = args.query or args.symbol or args.event or args.endpoint or args.file
    if not term:
        parser.print_help()
        print("\nExamples:")
        print('  python3 impact.py "EventEnvelope"')
        print('  python3 impact.py --symbol OutboxUploader')
        print('  python3 impact.py --event finance.receipt_uploaded')
        print('  python3 impact.py --endpoint /v1/events/mine')
        return

    # Build search pattern
    if args.file:
        basename = Path(args.file).name
        pattern = re.compile(rf"{re.escape(args.file)}|{re.escape(basename)}", re.IGNORECASE)
    else:
        pattern = re.compile(re.escape(term), re.IGNORECASE)

    # Search
    by_repo = defaultdict(list)
    sym_by_repo = defaultdict(list)
    registry_hits = []

    # Search registry for event types
    if args.event or (args.query and "." in args.query):
        registry_hits = search_registry(term)

    # Search repos
    for repo in iter_repos():
        # Symbol search
        if args.symbol:
            sym_hits = search_symbols(repo, args.symbol)
            if sym_hits:
                sym_by_repo[repo.name].extend(sym_hits)

        # Text search (always run for comprehensive results)
        hits = scan_repo(repo, pattern, max_hits=args.max)
        if hits:
            by_repo[repo.name].extend(hits)

    print_results(term, by_repo, sym_by_repo, registry_hits)


if __name__ == "__main__":
    main()

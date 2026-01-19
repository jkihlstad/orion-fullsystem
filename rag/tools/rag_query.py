import os, argparse
from pathlib import Path
from typing import List, Dict, Any

import lancedb
from rich.console import Console
from rich.table import Table

from rag_lib import OpenRouterEmbedder

TABLE_NAME = "code_chunks"
console = Console()

def get_db_dir() -> str:
    d = os.getenv("RAG_DB_DIR") or str(Path(__file__).resolve().parents[1] / "index")
    return d

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("q", help="query text")
    ap.add_argument("--repo", default="all", help="repo name or 'all'")
    ap.add_argument("--k", type=int, default=12, help="topK")
    ap.add_argument("--include_text", action="store_true", help="print chunk text")
    args = ap.parse_args()

    db_dir = get_db_dir()
    db = lancedb.connect(db_dir)
    table = db.open_table(TABLE_NAME)

    embedder = OpenRouterEmbedder()
    qvec = embedder.embed([args.q])[0]

    search = table.search(qvec).limit(args.k)

    if args.repo != "all":
        # LanceDB where uses SQL-like expressions
        repo_esc = args.repo.replace("'", "''")
        search = search.where(f"repo = '{repo_esc}'")

    results = search.select(["repo", "path", "language", "symbols", "start_line", "end_line", "chunk_text"]).to_list()

    t = Table(title=f"RAG results for: {args.q} (repo={args.repo})")
    t.add_column("#", justify="right")
    t.add_column("repo")
    t.add_column("path")
    t.add_column("lines", justify="right")
    t.add_column("lang")
    t.add_column("symbols")

    for i, r in enumerate(results, start=1):
        sym = ", ".join((r.get("symbols") or [])[:5])
        t.add_row(
            str(i),
            r["repo"],
            r["path"],
            f"{r['start_line']}-{r['end_line']}",
            r["language"],
            sym
        )

    console.print(t)

    if args.include_text:
        console.print("\n--- SNIPPETS ---\n")
        for i, r in enumerate(results, start=1):
            console.print(f"[{i}] {r['repo']}/{r['path']}:{r['start_line']}-{r['end_line']}\n")
            console.print(r["chunk_text"][:2000])
            console.print("\n" + "-" * 80 + "\n")

if __name__ == "__main__":
    main()

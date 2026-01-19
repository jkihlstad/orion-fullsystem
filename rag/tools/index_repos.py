import os, json, argparse
from pathlib import Path
from typing import List, Dict, Any

import lancedb
import pyarrow as pa

from rag_lib import (
    load_repos_config, file_ok, read_text, chunk_text, estimate_line_range,
    detect_language, extract_symbols, sha1, OpenRouterEmbedder, now_ms
)

TABLE_NAME = "code_chunks"

def get_db_dir() -> str:
    d = os.getenv("RAG_DB_DIR") or str(Path(__file__).resolve().parents[1] / "index")
    return d

def ensure_table(db):
    try:
        return db.open_table(TABLE_NAME)
    except Exception:
        schema = pa.schema([
            ("id", pa.string()),              # stable id: sha1(repo+path+chunkStart+chunkHash)
            ("repo", pa.string()),
            ("path", pa.string()),
            ("language", pa.string()),
            ("symbols", pa.list_(pa.string())),
            ("start_line", pa.int32()),
            ("end_line", pa.int32()),
            ("chunk_text", pa.string()),
            ("chunk_sha", pa.string()),
            ("mtime_ms", pa.int64()),
            ("indexed_at_ms", pa.int64()),
            ("embedding", pa.list_(pa.float32())),
        ])
        return db.create_table(TABLE_NAME, schema=schema)

def iter_repo_files(repo_root: Path):
    for p in repo_root.rglob("*"):
        if file_ok(p):
            yield p

def index_repo(db, table, embedder: OpenRouterEmbedder, repo_name: str, repo_path: Path,
               chunk_chars: int, overlap: int, batch_size: int):
    # We do a simple strategy:
    # - compute mtime
    # - for each file, chunk it and insert/update chunks
    # - delete stale chunks for files that changed (by path+repo & chunk_sha mismatch)

    repo_path = repo_path.resolve()
    print(f"\n[Index] {repo_name} -> {repo_path}")

    rows_to_upsert: List[Dict[str, Any]] = []
    embeddings_texts: List[str] = []

    # existing rows by (repo,path) to allow stale cleanup
    # We'll query per file for performance simplicity.
    for file_path in iter_repo_files(repo_path):
        text = read_text(file_path)
        mtime_ms = int(file_path.stat().st_mtime * 1000)
        lang = detect_language(file_path.suffix)
        syms = extract_symbols(text, lang)

        chunks = chunk_text(text, chunk_chars=chunk_chars, overlap=overlap)
        rel_path = str(file_path.relative_to(repo_path))

        # Pull existing chunks for this file
        try:
            existing = table.search().where(
                f"repo = '{repo_name}' AND path = '{rel_path.replace(chr(39), chr(39)+chr(39))}'"
            ).select(["id", "chunk_sha"]).to_list()
        except Exception:
            existing = []

        existing_by_sha = {r["chunk_sha"]: r["id"] for r in existing}
        keep_ids = set()

        for (start_char, end_char, chunk_str) in chunks:
            start_line, end_line = estimate_line_range(text, start_char, end_char)
            chunk_sha = sha1(chunk_str)

            stable_id = sha1(f"{repo_name}:{rel_path}:{start_line}:{end_line}:{chunk_sha}")

            # if we already have exact chunk_sha, keep it (no re-embed)
            if chunk_sha in existing_by_sha:
                keep_ids.add(existing_by_sha[chunk_sha])
                continue

            rows_to_upsert.append({
                "id": stable_id,
                "repo": repo_name,
                "path": rel_path,
                "language": lang,
                "symbols": syms,
                "start_line": int(start_line),
                "end_line": int(end_line),
                "chunk_text": chunk_str,
                "chunk_sha": chunk_sha,
                "mtime_ms": int(mtime_ms),
                "indexed_at_ms": int(now_ms()),
                "embedding": None,  # fill after embed
            })
            embeddings_texts.append(chunk_str)

            # batch embed + write
            if len(embeddings_texts) >= batch_size:
                vectors = embedder.embed(embeddings_texts)
                for i, v in enumerate(vectors):
                    rows_to_upsert[i]["embedding"] = [float(x) for x in v]
                table.add(rows_to_upsert, mode="overwrite")  # overwrite by id
                rows_to_upsert.clear()
                embeddings_texts.clear()

        # delete stale chunks for this file: anything existing not in keep_ids AND not same sha
        # We cannot easily delete by ids with this API in one call; do a where delete per file:
        # Strategy: if file changed, we keep exact chunk_sha matches and delete the rest.
        # We'll delete rows for this file whose chunk_sha not in current sha set.
        current_shas = {sha1(c[2]) for c in chunks}
        # escape quotes in path
        rel_escaped = rel_path.replace("'", "''")
        # delete all rows for this file whose chunk_sha not in current_shas (best effort)
        # build IN clause carefully if large; cap to avoid huge SQL
        if len(current_shas) <= 200:
            in_list = ",".join([f"'{s}'" for s in current_shas])
            try:
                table.delete(f"repo = '{repo_name}' AND path = '{rel_escaped}' AND chunk_sha NOT IN ({in_list})")
            except Exception:
                pass
        else:
            # too many chunks; delete all for file, reinsert (rare)
            try:
                table.delete(f"repo = '{repo_name}' AND path = '{rel_escaped}'")
            except Exception:
                pass

    # flush remaining
    if embeddings_texts:
        vectors = embedder.embed(embeddings_texts)
        for i, v in enumerate(vectors):
            rows_to_upsert[i]["embedding"] = [float(x) for x in v]
        table.add(rows_to_upsert, mode="overwrite")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=str(Path(__file__).resolve().parents[1] / "repos.json"))
    ap.add_argument("--repo", default="all", help="repo name or 'all'")
    ap.add_argument("--chunk_chars", type=int, default=1600)
    ap.add_argument("--overlap", type=int, default=200)
    ap.add_argument("--batch_size", type=int, default=32)
    args = ap.parse_args()

    cfg = load_repos_config(args.config)
    base_dir = Path(cfg["baseDir"]).expanduser()
    repos = cfg["repos"]

    db_dir = get_db_dir()
    os.makedirs(db_dir, exist_ok=True)
    db = lancedb.connect(db_dir)
    table = ensure_table(db)
    embedder = OpenRouterEmbedder()

    target = args.repo
    if target != "all":
        repos = [r for r in repos if r["name"] == target]
        if not repos:
            raise SystemExit(f"Repo not found: {target}")

    for r in repos:
        repo_name = r["name"]
        repo_path = base_dir / r["path"]
        if not repo_path.exists():
            print(f"[WARN] Missing path for {repo_name}: {repo_path}")
            continue
        index_repo(db, table, embedder, repo_name, repo_path, args.chunk_chars, args.overlap, args.batch_size)

    print("\nDone.")

if __name__ == "__main__":
    main()

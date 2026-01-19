import os
from pathlib import Path
from typing import Optional, List, Dict, Any

import lancedb
from fastapi import FastAPI
from pydantic import BaseModel
import uvicorn

from rag_lib import OpenRouterEmbedder

TABLE_NAME = "code_chunks"

def get_db_dir() -> str:
    return os.getenv("RAG_DB_DIR") or str(Path(__file__).resolve().parents[1] / "index")

app = FastAPI()
embedder = OpenRouterEmbedder()
db = lancedb.connect(get_db_dir())
table = db.open_table(TABLE_NAME)

class QueryReq(BaseModel):
    q: str
    repo: str = "all"
    k: int = 12
    includeText: bool = False

@app.post("/query")
def query(req: QueryReq):
    qvec = embedder.embed([req.q])[0]
    search = table.search(qvec).limit(req.k)
    if req.repo != "all":
        repo_esc = req.repo.replace("'", "''")
        search = search.where(f"repo = '{repo_esc}'")
    cols = ["repo", "path", "language", "symbols", "start_line", "end_line"]
    if req.includeText:
        cols.append("chunk_text")
    results = search.select(cols).to_list()
    return {"ok": True, "results": results}

@app.get("/health")
def health():
    return {"ok": True}

if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=7777)
